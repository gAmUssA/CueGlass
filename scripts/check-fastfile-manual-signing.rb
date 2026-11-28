# frozen_string_literal: true

# Offline check that the mac build lane exports with manual signing, names a
# profile, and does not read App Store Connect API key variables. mac beta and
# mac release must still require that key.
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
PROFILE_ENTRY = /
  (?<key>[A-Z][A-Z0-9_]*|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
  \s*=>\s*
  (?<value>nil|[A-Za-z_][A-Za-z0-9_]*(?:\(\s*\))?|"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')
/x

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

def manual_signing_problems(source)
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
  unless source.match?(/^def #{PROFILE_HELPER}\b/)
    problems << "Fastfile has no top-level def #{PROFILE_HELPER}"
  end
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
    warn "Restore signingStyle manual, both certificate names, and a provisioningProfiles value for #{BUNDLE_ID} that calls #{PROFILE_HELPER} or is a non-empty string. Keep the top-level def #{PROFILE_HELPER}, and keep App Store Connect variables off the build lane."
    return 1
  end
  puts "ok: mac build exports with manual signing and does not read App Store Connect variables"
  0
end

exit(main(ARGV)) if $PROGRAM_NAME == __FILE__
