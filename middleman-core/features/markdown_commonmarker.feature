Feature: Markdown (CommonMarker) support
  Scenario: CommonMark parsing and options apply across Markdown extensions
    Given a fixture app "markdown-app"
    And a file named "config.rb" with:
      """
      set :markdown_engine, :commonmarker
      set :markdown, HARDBREAKS: true
      """
    And a file named "source/heading.html.md" with:
      """
      #no space
      """
    Given the Server is running at "markdown-app"
    When I go to "/heading.html"
    Then I should see "<p>#no space</p>"
    When I go to "/hard_wrap.html"
    Then I should see "hard<br />"

  Scenario: A custom engine prefix still resolves its own CommonmarkerTemplate
    Given a fixture app "markdown-app"
    And a file named "config.rb" with:
      """
      engines = Module.new
      engines.const_set(:CommonmarkerTemplate, Class.new(Tilt::PlainTemplate))
      set :markdown_engine_prefix, engines
      set :markdown_engine, :commonmarker
      """
    Given the Server is running at "markdown-app"
    When I go to "/strikethrough.html"
    Then I should see "~~Nope~~"
