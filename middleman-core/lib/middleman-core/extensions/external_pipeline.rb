class Middleman::Extensions::ExternalPipeline < ::Middleman::Extension
  self.supports_multiple_instances = true

  option :name, nil, 'The name of the pipeline', required: true
  option :command, nil, 'The command to initialize', required: true
  option :source, nil, 'Path to merge into sitemap', required: true
  option :latency, 0.25, 'Latency between refreshes of source'
  option :disable_background_execution, false, "Don't run the command in a separate background thread"
  option :ignore_exit_code, false, 'Ignore exit code for restart or stop of a command'

  def initialize(app, config={}, &block)
    super

    return if app.mode?(:config)

    require 'thread'
    require 'fileutils'

    source_path = File.expand_path(options[:source], app.root)

    # Make sure it exists, or `listen` will explode.
    ::FileUtils.mkdir_p(source_path)

    @watcher = app.files.watch :source,
                               path: source_path,
                               latency: options[:latency],
                               frontmatter: false

    @current_thread = nil
    app.reload(&method(:reload!))

    logger.info "== Executing: `#{options[:command]}`"

    if app.build? || options[:disable_background_execution]
      watch_command!(false)

      @watcher.poll_once!
    else
      watch_command!(true)
    end
  end

  def reload!
    if @current_thread
      logger.info "== Stopping: `#{options[:command]}`"

      @current_thread.stop
      @current_thread = nil
    end
  end

  def watch_command!(async)
    @current_thread = ChildProcess.new(options[:command], suspend: 2)

    @current_thread.start

    watch_thread = Thread.new do
      while buf = @current_thread.io.gets
        without_newline = buf.sub(/\n$/, '')
        logger.info "== External: #{without_newline}" unless without_newline.empty?
      end

      @current_thread.wait

      if !options[:ignore_exit_code] && !@current_thread.exitstatus.nil? && @current_thread.exitstatus != 0
        logger.error '== External: Command failed with non-zero exit status'
        exit(1)
      end
    end

    watch_thread.join unless async
  rescue ::Errno::ENOENT => e
    logger.error "== External: Command failed with message: #{e.message}"
    exit(1)
  end

  # Runs a command via IO.popen and manages its lifecycle: waiting for it
  # to exit, and stopping it by sending a sequence of increasingly severe
  # signals (TERM, QUIT, KILL by default), pausing `suspend` seconds between
  # each one to give the child a chance to exit cleanly.
  class ChildProcess
    attr_reader :io, :pid

    def initialize(command, suspend: 4, signals: %w[TERM QUIT KILL])
      @command = command
      @suspend = suspend
      @signals = signals
      @io = @pid = @status = nil
    end

    # Starts the child process. Its stdout is connected to the returned IO.
    def start
      @io = ::IO.popen(@command, 'r')
      @pid = @io.pid
      @status = nil
      @io
    end

    # Waits for the child process to exit and returns its exit status.
    def wait(flags=0)
      return if @pid.nil?

      _, @status = ::Process.wait2(@pid, flags) unless @status
      exitstatus
    end

    # The exit status of the child, or nil if it has not exited or was
    # terminated by a signal.
    def exitstatus
      @status&.exitstatus
    end

    def alive?
      return false if @pid.nil?

      wait(::Process::WNOHANG | ::Process::WUNTRACED)
      ::Process.kill(0, @pid)
      true
    rescue ::Errno::ESRCH, ::Errno::ENOENT
      false
    end

    # Stops the child process if it is still running and closes the pipe.
    def stop
      kill if alive?
      @io.close unless @io.nil? || @io.closed?
      @io = nil
      self
    end

    private

    def kill
      @signals.each do |sig|
        begin
          ::Process.kill(sig, @pid)
        rescue ::Errno::ESRCH, ::Errno::ENOENT
          return
        end

        return unless alive?

        sleep @suspend

        return unless alive?
      end
    end
  end
end
