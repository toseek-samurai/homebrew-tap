require "json"

class ShinContextEngine < Formula
  desc "Local context engine for coding agents with MCP, desktop and terminal monitors"
  homepage "https://github.com/toseek-samurai/shin-context-engine"
  url "https://github.com/toseek-samurai/shin-context-engine/archive/refs/tags/v2.0.5-dev.149.tar.gz"
  version "2.0.5-dev.149"
  sha256 "f1769598076f96807ddbcc20a5c999a26f997f7316fc3e7e5d419e05f393190e"
  license "Apache-2.0"

  class ShinNativeKitRequirement < Requirement
    fatal true

    satisfy(build_env: false) do
      # Keep ordinary upgrades available if the user retained the Homebrew package.
      next true if (HOMEBREW_PREFIX/"opt/shin-context-engine/INSTALL_RECEIPT.json").file?

      prefix = Pathname.new(Dir.home).realpath/".local/opt/shin-local"
      receipt = prefix/".shin-installation.json"
      cli = prefix/"bin/shin-ce"
      owned_files = receipt.file? && receipt.owned? && !receipt.symlink? &&
                    cli.file? && cli.owned? && !cli.symlink? && cli.executable?
      next true unless owned_files

      installation = JSON.parse(receipt.read(64 * 1024))
      !installation.is_a?(Hash) || installation["schema_version"] != "shin.local-installation.v1" ||
        installation["prefix"] != prefix.to_s
    rescue JSON::ParserError, IOError, SystemCallError
      true
    end

    def message
      "Shin is already installed as a native kit. In Monitor, choose Settings > Updates > Check for updates."
    end
  end

  depends_on "cmake" => :build
  depends_on "ninja" => :build
  depends_on ShinNativeKitRequirement => :build
  depends_on macos: :sequoia
  depends_on "openssl@3"

  on_macos do
    # Homebrew otherwise prefers older CLT over a selected newer Xcode SDK.
    depends_on xcode: ["26.0", :build] if MacOS::CLT.version < "26.0"
  end

  resource "shin_abseil" do
    url "https://github.com/abseil/abseil-cpp/archive/refs/tags/20260817.0.tar.gz"
    sha256 "f7e05179df39c45434cad433f5783840bb3788ef322976f9138bc6b72b3a107d"
  end

  resource "shin_ftxui" do
    url "https://github.com/ArthurSonzogni/FTXUI/archive/refs/tags/v7.0.3.tar.gz"
    sha256 "e7c62ffe19009759821b4f0f8df7f2a6fb83784c3a9f1477d81f56d3ee723c88"
  end

  resource "shin_imgui" do
    url "https://github.com/ocornut/imgui/archive/refs/tags/v1.93.0.tar.gz"
    sha256 "f7bf6bc76e5d79d40d751096663e6c5d18daf08129dd52e7f7b09e4251c8eeee"
  end

  resource "shin_libuv" do
    url "https://github.com/libuv/libuv/archive/refs/tags/v1.53.0.tar.gz"
    sha256 "279f3f67a24bb9921fe999ca6cd5e332fade8d515873ef9ba054b70e70a31d9e"
  end

  resource "shin_mcp" do
    url "https://github.com/jesspig/modelcontextprotocol-cpp-sdk/archive/2304f1bb43e37034f5abf51fd9bd44f555966942.tar.gz"
    sha256 "66370718e998119f8bc17c1ac00c8e67d3e1b36ca8d88b84ef3d5aecbe468553"
  end

  resource "shin_re2" do
    url "https://github.com/google/re2/archive/refs/tags/2025-11-05.tar.gz"
    sha256 "87f6029d2f6de8aa023654240a03ada90e876ce9a4676e258dd01ea4c26ffd67"
  end

  resource "shin_sqlite" do
    url "https://www.sqlite.org/2026/sqlite-amalgamation-3540100.zip"
    sha256 "0a9c8e34352dad46006aa82836d5383bff9dc6bc9ce5a60553c05aa30e6ad1f9"
  end

  resource "shin_toml" do
    url "https://github.com/marzer/tomlplusplus/archive/refs/tags/v3.4.0.tar.gz"
    sha256 "8517f65938a4faae9ccf8ebb36631a38c1cadfb5efa85d9a72e15b9e97d25155"
  end

  resource "shin_yaml" do
    url "https://github.com/yaml/libyaml/archive/refs/tags/0.2.5.tar.gz"
    sha256 "fa240dbf262be053f3898006d502d514936c818e422afdcf33921c63bed9bf2e"
  end

  def install
    probe = buildpath/"shin-toolchain-check.cpp"
    probe.write <<~CPP
      #include <stop_token>
      #include <thread>
      int main() { std::jthread worker([](std::stop_token) {}); }
    CPP
    unless quiet_system(ENV.cxx, "-std=c++20", probe, "-o", buildpath/"shin-toolchain-check")
      odie <<~EOS
        Shin needs C++20 std::jthread and std::stop_token.
        Update Apple's Command Line Tools to Xcode 26 or newer, or select a current Xcode toolchain.
        On macOS 15, install current system updates first if those tools are unavailable.
        Apple Developer Program membership is not required.
      EOS
    end
    args = std_cmake_args + %W[
      -DBUILD_TESTING=OFF
      -DSHIN_OBSERVER_SOURCE_DISCOVERY=ON
      -DSHIN_OBSERVER_MCP=ON
      -DSHIN_OBSERVER_TRAY=ON
      -DSHIN_OBSERVER_LOCAL_KIT=OFF
      -DSHIN_OBSERVER_HOMEBREW_PREFIX=#{opt_prefix}
      -DFETCHCONTENT_FULLY_DISCONNECTED=ON
      -DOPENSSL_ROOT_DIR=#{formula_opt_prefix("openssl@3")}
    ]
    resources.each do |r|
      destination = buildpath/"dependencies"/r.name
      r.stage { destination.install Dir["*"] }
      args << "-DFETCHCONTENT_SOURCE_DIR_#{r.name.upcase}=#{destination}"
    end
    system "cmake", "-S", "observer", "-B", "build", "-G", "Ninja", *args
    system "cmake", "--build", "build"
    system "cmake", "--install", "build"
    (bin/"shin-monitor").write <<~SH
      #!/bin/sh
      exec /usr/bin/open -a "#{opt_prefix}/Shin Monitor.app" --args "$@"
    SH
    (bin/"shin-monitor").chmod 0755
  end

  service do
    run [opt_bin/"shin-ce", "serve", "--registered", "--home", "#{Dir.home}/.shin-ce"]
    keep_alive true
    working_dir Dir.home
    log_path var/"log/shin-context-engine.log"
    error_log_path var/"log/shin-context-engine.log"
  end

  def caveats
    <<~EOS
      Preview package with Core, CLI/TUI, MCP, usage collector and desktop Monitor.
      Connect a project:
        shin-ce init --root /path/to/project
        shin-monitor
        shin-ce stats
      For login startup, stop the session service and use Homebrew:
        shin-ce service-stop
        brew services start toseek-samurai/tap/shin-context-engine
      To upgrade Shin:
        brew upgrade toseek-samurai/tap/shin-context-engine
      For the first upgrade from an older service, see:
        https://github.com/toseek-samurai/shin-context-engine/blob/main/docs/homebrew.md#upgrade
      On Apple Silicon with dev.150 or later, use Check for updates from
      the Shin menu bar icon to switch to native Monitor updates.
    EOS
  end

  test do
    project = testpath/"sample project"
    project.mkpath
    (project/"sample.cpp").write "int readLimit() { return 17; }\n"
    home = testpath/"state"
    flags = "--root #{project.to_s.shellescape} --home #{home}"
    result = JSON.parse(shell_output("#{bin}/shin-ce init #{flags} --no-service"))
    assert result.fetch("local_ready")
    result = JSON.parse(shell_output("#{bin}/shin-ce query readLimit #{flags}"))
    assert_includes result.fetch("source_context"), "return 17"
    config = JSON.parse(shell_output("#{bin}/shin-ce mcp-config --root #{project.to_s.shellescape} --home #{home}"))
    assert_equal (opt_bin/"shin-mcp").to_s, config.fetch("server").fetch("command")
    refusal = JSON.parse(shell_output("#{bin}/shin-ce update-check 2>&1", 2))
    assert_equal "package-managed-installation", refusal.fetch("error").fetch("code")
    assert_path_exists bin/"shin-context"
    assert_path_exists bin/"shin-monitor"
    assert_path_exists prefix/"Shin Monitor.app"
    %w[shin-context shin-observer].each do |component|
      assert_path_exists share/component/"licenses/re2/LICENSE"
      assert_path_exists share/component/"licenses/abseil/LICENSE"
    end
    assert_path_exists share/"shin-observer/licenses/libuv/LICENSE"
    assert_path_exists share/"shin-observer/licenses/libuv/LICENSE-extra"
    refute_path_exists bin/"shin-updater"
  end
end
