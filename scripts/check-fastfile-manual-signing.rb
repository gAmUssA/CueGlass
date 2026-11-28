# frozen_string_literal: true

# Offline check that the mac build lane exports with manual signing, names a
# profile, and does not read App Store Connect API key variables. Comments do
# not count. mac beta and mac release must still require that key.
# Usage: bundle exec ruby scripts/check-fastfile-manual-signing.rb [Fastfile path]
# Exit codes: 0 the lanes match, 1 at least one assertion failed, 2 usage or unreadable file.
# Makes no network call and needs no credentials.

BUNDLE_ID = "io.gamov.cueglass"
SIGNING_STYLE = "manual"
CERTIFICATE_NAMES = [
  "Apple Distribution",
  "3rd Party Mac Developer Installer"
].freeze
# ENV[ is intentionally absent. app_store_provisioning_profile_name reads one variable.
ASC_MARKERS = %w[
  APP_STORE_CONNECT_API_KEY_ID
  APP_STORE_CONNECT_API_ISSUER_ID
  APP_STORE_CONNECT_API_KEY_PATH
  app_store_connect_api_key
  app_store_connect_credentials
  app_store_connect_key_for_upload
  authenticationKeyPath
  authenticationKeyID
  authenticationKeyIssuerID
  xcargs
].freeze
PROFILE_HELPER = "app_store_provisioning_profile_name"
DEFAULT_PROFILE_CONSTANT = "DEFAULT_APP_STORE_PROVISIONING_PROFILE"
PROFILE_ENTRY = /
  (?<key>[A-Z][A-Z0-9_]*|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
  \s*=>\s*
  (?<value>nil|[A-Za-z_][A-Za-z0-9_]*(?:\(\s*\))?|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
/x

# Drops a # comment that is outside a single- or double-quoted string.
# The # of "#{...}" is not a comment start. A later # inside that
# interpolation is code. A # inside a quoted string is kept.
# The Fastfile has no %q, regex, or heredoc literals; those are not handled.
def without_ruby_comments(source)
  source.each_line.map { |line| strip_ruby_comment(line) }.join
end

def strip_ruby_comment(line)
  newline = line.end_with?("\n") ? "\n" : ""
  body = line.chomp
  out = +""
  state = :code
  interp = []
  i = 0
  while i < body.length
    char = body[i]
    nxt = body[i + 1]
    case state
    when :code
      if char == "#"
        break
      elsif char == '"'
        state = :dquote
        out << char
      elsif char == "'"
        state = :squote
        out << char
      elsif char == "}" && !interp.empty?
        state = interp.pop
        out << char
      else
        out << char
      end
    when :dquote
      out << char
      if char == "\\" && nxt
        out << nxt
        i += 1
      elsif char == '"'
        state = :code
      elsif char == "#" && nxt == "{"
        out << nxt
        i += 1
        interp.push(:dquote)
        state = :code
      end
    when :squote
      out << char
      if char == "\\" && (nxt == "\\" || nxt == "'")
        out << nxt
        i += 1
      elsif char == "'"
        state = :code
      end
    end
    i += 1
  end
  "#{out}#{newline}"
end

def string_constants(source)
  source.each_line.with_object({}) do |line, constants|
    match = line.match(/^([A-Z][A-Z0-9_]*)\s*=\s*"([^"]*)"\s*$/)
    constants[match[1]] = match[2] if match
  end
end

def extract_lane(source, lane_name)
  lines = source.lines
  start_index = lines.index { |line| line.match?(/^\s*lane\s+:#{Regexp.escape(lane_name)}\s+do\b/) }
  return nil if start_index.nil?

  indent = lines[start_index][/^\s*/]
  body = []
  lines[(start_index + 1)..].each do |line|
    break if line.match?(/^#{indent}end\s*(?:#.*)?$/)

    body << line
  end
  body.join
end

def carries?(text, constants, expected)
  return true if text.include?(%("#{expected}"))
  return true if text.include?(%('#{expected}'))

  constants.any? { |name, value| value == expected && text.include?(name) }
end

def bundle_profile_key?(key, constants)
  if key.start_with?('"', "'")
    key[1..-2] == BUNDLE_ID
  else
    constants[key] == BUNDLE_ID
  end
end

def profile_value_problem(value)
  return nil if value == PROFILE_HELPER || value == "#{PROFILE_HELPER}()"

  literal = value.match(/\A"(.*)"\z/m) || value.match(/\A'(.*)'\z/m)
  if literal
    return "mac build provisioningProfiles value for #{BUNDLE_ID} is empty" if literal[1].empty?

    return nil
  end
  return "mac build provisioningProfiles value for #{BUNDLE_ID} is nil" if value == "nil"

  "mac build provisioningProfiles value for #{BUNDLE_ID} must be the call #{PROFILE_HELPER} or a non-empty string literal"
end

def provisioning_profiles_problem(body, constants)
  match = body.match(/["']provisioningProfiles["']\s*=>\s*\{([^}]*)\}/m)
  return "mac build has no provisioningProfiles entry for #{BUNDLE_ID}" unless match

  problem = "mac build has no provisioningProfiles entry for #{BUNDLE_ID}"
  found = false
  match[1].scan(PROFILE_ENTRY) do
    key = Regexp.last_match[:key]
    value = Regexp.last_match[:value]
    next unless bundle_profile_key?(key, constants)

    found = true
    problem = profile_value_problem(value)
  end
  return "mac build has no provisioningProfiles entry for #{BUNDLE_ID}" unless found

  problem
end

def helper_reference_problem(source)
  return "Fastfile has no top-level def #{PROFILE_HELPER}" unless source.match?(/^def #{PROFILE_HELPER}\b/)

  body = source[/^def #{PROFILE_HELPER}\b.*?^end\n/m]
  return "#{PROFILE_HELPER} does not reference #{DEFAULT_PROFILE_CONSTANT}" unless body&.include?(DEFAULT_PROFILE_CONSTANT)

  nil
end

def default_profile_constant_problem(constants)
  value = constants[DEFAULT_PROFILE_CONSTANT]
  return "#{DEFAULT_PROFILE_CONSTANT} is not a non-empty string literal" if value.nil?
  return "#{DEFAULT_PROFILE_CONSTANT} is empty" if value.empty?

  nil
end

def manual_signing_problems(source)
  source = without_ruby_comments(source)
  constants = string_constants(source)
  problems = []
  build = extract_lane(source, "build")
  if build.nil?
    return ["lane :build was not found — keep a mac build lane that exports with manual signing"]
  end

  unless build.include?("signingStyle") && carries?(build, constants, SIGNING_STYLE)
    problems << "mac build does not set signingStyle to manual"
  end
  CERTIFICATE_NAMES.each do |name|
    problems << "mac build does not carry the certificate name #{name}" unless carries?(build, constants, name)
  end
  profile_problem = provisioning_profiles_problem(build, constants)
  problems << profile_problem if profile_problem
  helper_problem = helper_reference_problem(source)
  problems << helper_problem if helper_problem
  constant_problem = default_profile_constant_problem(constants)
  problems << constant_problem if constant_problem
  found = ASC_MARKERS.select { |marker| build.include?(marker) }
  unless found.empty?
    problems << "mac build reads App Store Connect or authentication state (#{found.join(', ')}) — remove it from the build lane; beta and release keep the key"
  end
  %w[beta release].each do |lane_name|
    lane = extract_lane(source, lane_name)
    if lane.nil? || !lane.include?("app_store_connect_credentials")
      problems << "lane #{lane_name} does not require the App Store Connect API key — call app_store_connect_credentials before upload"
    end
  end
  problems
end

def main(argv)
  path = argv.fetch(0, File.expand_path("../fastlane/Fastfile", __dir__))
  unless File.file?(path)
    warn "Fastfile not found at #{path} — pass its path as the first argument"
    return 2
  end

  source = File.read(path)
  problems = manual_signing_problems(source)
  unless problems.empty?
    warn "Manual signing check failed for #{path}:"
    problems.each { |problem| warn "  - #{problem}" }
    warn "Restore signingStyle manual, both certificate names, and a provisioningProfiles value for #{BUNDLE_ID} that calls #{PROFILE_HELPER} or is a non-empty string. Keep #{DEFAULT_PROFILE_CONSTANT} a non-empty string literal, reference it from the top-level def #{PROFILE_HELPER}, and keep App Store Connect variables off the build lane. Comments do not count."
    return 1
  end
  puts "ok: mac build exports with manual signing and does not read App Store Connect variables"
  0
end

exit(main(ARGV)) if $PROGRAM_NAME == __FILE__
