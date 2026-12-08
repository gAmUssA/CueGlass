# frozen_string_literal: true

# Reads the TestFlight "What to Test" text for the build being uploaded.
# The file starts with "build: N"; N must equal CURRENT_PROJECT_VERSION in project.yml,
# so text written for an earlier build is refused.
# Usage: ruby fastlane/what_to_test.rb NOTES_FILE PROJECT_YML
# Exit codes: 0 prints the text, 1 refused, 2 usage.

module WhatToTest
  class Refused < StandardError; end

  MAX_BYTES = 4000

  def self.build_number(project_yml)
    found = File.read(project_yml, encoding: "UTF-8")[/^\s*CURRENT_PROJECT_VERSION:\s*['"]?(\d+)/, 1]
    raise Refused, "No CURRENT_PROJECT_VERSION in #{project_yml}" unless found

    found
  end

  def self.read(notes_file, project_yml)
    expected = build_number(project_yml)
    fix = "write what testers should check in #{notes_file}, starting with the line 'build: #{expected}'"
    raise Refused, "No What to Test file; #{fix}" unless File.file?(notes_file)

    header, body = File.read(notes_file, encoding: "UTF-8").split("\n", 2)
    written_for = header.to_s[/\Abuild:\s*(\d+)\s*\z/, 1]
    raise Refused, "What to Test is not for build #{expected}; #{fix}" unless written_for == expected

    text = body.to_s.strip
    raise Refused, "What to Test is empty; #{fix}" if text.empty?
    raise Refused, "What to Test exceeds #{MAX_BYTES} bytes; shorten #{notes_file}" if text.bytesize > MAX_BYTES

    text
  end
end

if $PROGRAM_NAME == __FILE__
  if ARGV.length != 2
    warn "usage: ruby fastlane/what_to_test.rb NOTES_FILE PROJECT_YML"
    exit 2
  end
  begin
    puts WhatToTest.read(*ARGV)
  rescue WhatToTest::Refused => e
    warn e.message
    exit 1
  end
end
