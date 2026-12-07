require "formulary"
require "formula_installer"
require "tmpdir"

formula = Formulary.from_path(Pathname.new(__dir__).parent/"Formula/shin-context-engine.rb")
requirement = formula.requirements.find { |item| item.name == "shinnativekit" }
raise "Missing native installation requirement" unless requirement&.fatal? && requirement.build?

Dir.mktmpdir("shin-brew-native-") do |directory|
  fixture = Pathname.new(directory).realpath
  user_directory = fixture/"user"
  user_directory.mkpath
  Dir.define_singleton_method(:home) { user_directory.to_s }
  brew_prefix = fixture/"brew"
  requirement.class.const_set(:HOMEBREW_PREFIX, brew_prefix)

  raise "A new user cannot install" unless requirement.satisfied?

  prefix = user_directory/".local/opt/shin-local"
  cli = prefix/"bin/shin-ce"
  cli.parent.mkpath
  cli.write("#!/bin/sh\nexit 99\n")
  cli.chmod(0755)
  receipt = prefix/".shin-installation.json"
  receipt.write("{")
  raise "An invalid receipt blocked installation" unless requirement.satisfied?

  receipt.write(JSON.generate(schema_version: "shin.local-installation.v1", prefix: prefix.to_s))
  raise "A fresh Homebrew install would duplicate the native kit" if requirement.satisfied?

  begin
    FormulaInstaller.new(formula).send(:check_requirements, { formula => [requirement] })
    raise "Homebrew did not enforce the native installation requirement"
  rescue UnsatisfiedRequirements
    raise "Missing Monitor instructions" unless requirement.message.include?("Settings > Updates > Check for updates")
  end

  brew_receipt = brew_prefix/"opt/shin-context-engine/INSTALL_RECEIPT.json"
  brew_receipt.parent.mkpath
  brew_receipt.write("{}")
  raise "An existing Homebrew package cannot upgrade" unless requirement.satisfied?

  brew_receipt.delete
  cli.delete
  raise "A leftover receipt blocked installation" unless requirement.satisfied?
end

puts "Homebrew native installation requirement passed"
