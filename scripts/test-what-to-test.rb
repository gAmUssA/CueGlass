# frozen_string_literal: true

# Accept and reject cases for fastlane/what_to_test.rb, run through its command line.

require "open3"
require "rbconfig"
require "tmpdir"

root = File.expand_path("..", __dir__)
tool = File.join(root, "fastlane/what_to_test.rb")
failures = []

check = lambda do |label, notes, expected_status, expected_text|
  Dir.mktmpdir do |dir|
    project = File.join(dir, "project.yml")
    File.write(project, "    CURRENT_PROJECT_VERSION: '7'\n")
    file = File.join(dir, "notes.txt")
    File.write(file, notes) unless notes.nil?
    out, err, status = Open3.capture3(RbConfig.ruby, tool, file, project)
    ok = status.exitstatus == expected_status && (out + err).include?(expected_text)
    failures << "#{label}: exit #{status.exitstatus}, #{(out + err).strip}" unless ok
    puts "ok: #{label}" if ok
  end
end

check.call("accepts text for this build", "build: 7\nCheck the inspector.\n", 0, "Check the inspector.")
check.call("rejects a missing file", nil, 1, "No What to Test file")
check.call("rejects the previous build's text", "build: 6\nOld notes.\n", 1, "not for build 7")
check.call("rejects text without a build line", "Check the inspector.\n", 1, "not for build 7")
check.call("rejects an empty body", "build: 7\n\n  \n", 1, "is empty")
check.call("rejects oversized text", "build: 7\n#{'a' * 4001}\n", 1, "exceeds 4000 bytes")

out, err, status = Open3.capture3(
  RbConfig.ruby, tool, File.join(root, "fastlane/testflight/what-to-test.txt"), File.join(root, "project.yml"))
if status.success? && !out.strip.empty?
  puts "ok: the committed notes match the committed build number"
else
  failures << "committed notes: #{err.strip}"
end

abort(failures.join("\n")) unless failures.empty?
