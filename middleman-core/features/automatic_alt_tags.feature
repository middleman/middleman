Feature: Automatically detect and insert image dimensions into tags
  In order to speed up development and appease YSlow

  Scenario: Rendering an image with the feature enabled
    Given "automatic_alt_tags" feature is "enabled"
    And the Server is running at "automatic-alt-tags-app"
    When I go to "/auto-image-sizes.html"
    Then I should see 'alt="Blank"'

  Scenario: Keeping the alt text that is given to image_tag
    Given "automatic_alt_tags" feature is "enabled"
    And the Server is running at "automatic-alt-tags-app"
    When I go to "/given-alt-tags.html"
    Then I should see 'alt="Meaningful alt text"'
    And I should see 'alt="String key"'
    And I should see 'alt=""'
    And I should not see "Blank"
