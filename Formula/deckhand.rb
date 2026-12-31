class Deckhand < Formula
  desc "Host app and web simulator for a cmux/Claude Code macro keypad"
  homepage "https://github.com/zemyblue/homebrew-tap"
  # deckhand up to 0.4.0 finds the newest version by this text: /releases/download/v0.5.0/deckhand-
  url "https://github.com/zemyblue/homebrew-tap/releases/download/deckhand-0.5.0/deckhand-0.5.0.tar.gz"
  sha256 "c06f9e7468a7bbe3cb1d27c9af0080733a7983156781a6d46f8389aa3bfbaefc"

  bottle do
    root_url "https://github.com/zemyblue/homebrew-tap/releases/download/deckhand-0.5.0"
    sha256 cellar: :any_skip_relocation, arm64_sequoia: "f1952d06d2f5aa1d0d5b347a0f1cbdcc3e5ae6e43f71e3169cb81fa3118bace4"
  end

  depends_on arch: :arm64 # Apple silicon only: no Intel bottle is built
  depends_on :macos
  depends_on "python@3.14"

  # pure Python (USB serial link to the keypad): copied in, nothing to build
  resource "pyserial" do
    url "https://files.pythonhosted.org/packages/1e/7d/ae3f0a63f41e4d2f6cb66a5b57197850f919f59e558159a4dd3a818f5082/pyserial-3.5.tar.gz"
    sha256 "3c77e014170dfffbd816e6ffc205e9842efb10be9f58ec16d3e8675b4925cddb"
  end

  resource "pyobjc-core" do
    url "https://files.pythonhosted.org/packages/41/a5/463dc32a6c32cff57b4678298a13cd830d7ab09cfec3d7e80f20a2f414fd/pyobjc_core-13.0-cp314-cp314-macosx_10_15_universal2.whl"
    sha256 "fe470bd7b8163b4b8d216b1ebe5b227f01c0fa1c4e0085d7ccade269dec02bb0"
  end

  resource "pyobjc-framework-cocoa" do
    url "https://files.pythonhosted.org/packages/b4/bb/f683ec329180e1931c8d592c882defebca8810e019cf4bc8727fa36b7d89/pyobjc_framework_cocoa-13.0-cp314-cp314-macosx_10_15_universal2.whl"
    sha256 "88be6d452e7531f695ce6d41428aa74bcaade9ddbc50af592419b9f2fbb7c879"
  end

  resource "pyobjc-framework-corebluetooth" do
    url "https://files.pythonhosted.org/packages/85/fc/767e3d3f2d032e512912a4990f043f64806a462ad189827d4ffe9f87a947/pyobjc_framework_corebluetooth-13.0-cp314-cp314-macosx_10_15_universal2.whl"
    sha256 "2803bb9a03a0adb5a77df9995e116b6f3773480e9195dbdb6d20ee8385d0bfb2"
  end

  resource "pyobjc-framework-libdispatch" do
    url "https://files.pythonhosted.org/packages/d3/d3/15fcfa0f98bdfea20735b6e7ab4c17fc907785cb44c5646ccc2ba05a444e/pyobjc_framework_libdispatch-13.0-cp314-cp314-macosx_10_15_universal2.whl"
    sha256 "b725e5ea9a881258d94646a3e09287c3608d560539abe04c75ba8b95847fe999"
  end

  resource "bleak" do
    url "https://files.pythonhosted.org/packages/4d/f4/25642dbebe4d7aff3b36f95eae40c46a31f40b0f30f8c87b057456534ae3/bleak-3.1.0-py3-none-any.whl"
    sha256 "3cb08e03039f6e477c276252540416b287d4e3de63a86732780ff93a2f6e73ef"
  end

  def install
    libexec.install "deckhand", "deckhand_core"
    libexec.install "keypad" if File.directory?("keypad")
    resource("pyserial").stage { libexec.install "serial" }
    # a wheel is a zip of importable files: unpack it next to the packages (no pip, nothing to build)
    %w[
      pyobjc-core
      pyobjc-framework-cocoa
      pyobjc-framework-corebluetooth
      pyobjc-framework-libdispatch
      bleak
    ].each do |r|
      system "unzip", "-q", "-o", resource(r).cached_download, "-d", libexec
    end
    rm_r libexec/"PyObjCTest" # pyobjc's own test suite: not needed to run
    # launch.py sits next to the packages, so Python finds them; -E -s ignores PYTHONPATH and the user's
    # site-packages, so only these files are imported
    (libexec/"launch.py").write <<~PY
      import sys
      sys.argv[0] = "#{opt_bin}/deckhand" # what `deckhand usage --on` writes down: this link stays on upgrade
      from deckhand.cli import main
      sys.exit(main())
    PY
    (bin/"deckhand").write <<~SH
      #!/bin/bash
      exec "#{formula_opt_bin("python@3.14")}/python3.14" -E -s "#{libexec}/launch.py" "$@"
    SH
  end

  # login agent, registered by `deckhand setup` (which first switches cmux to automation mode, with consent, when
  # cmux is the chosen terminal app)
  service do
    run [opt_bin/"deckhand", "device", "--full", "--wait-terminal", "--menubar"]
    keep_alive true
    # launchd runs an agent at a lowered priority with coalesced timers by default: the voice key's repeats then
    # come 115 ms apart (measured 2026-11-18), a hair under the 120 ms at which Claude Code sees the key go up,
    # and over it on a busy Mac. Interactive = scheduled like an app the person is using.
    process_type :interactive
    environment_variables PATH: std_service_path_env
    log_path var/"log/deckhand.log"
    error_log_path var/"log/deckhand.log"
  end

  def caveats
    <<~EOS
      Start with the Mac at login (asks first, changes cmux socket access): deckhand setup
      Check the setup:               deckhand doctor
      Simulator without the keypad:  deckhand simulate --web --demo
      Update:                        brew upgrade deckhand
                                     then menu bar > "deckhand 다시 시작" (or log in again).
                                     (brew services restart also works, but macOS then shows its
                                     "background item" notice again.)
      Wireless keypad:               pair it in System Settings > Bluetooth; macOS then asks once whether
                                     "python" may use Bluetooth: allow it.
      Undo setup:                    deckhand uninstall
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/deckhand --version")
    assert_match "--web", shell_output("#{bin}/deckhand simulate --help")
    # the menu bar's AppKit (unpacked pyobjc wheels) imports with the formula's Python
    system formula_opt_bin("python@3.14")/"python3.14", "-E", "-s", "-c",
           "import sys; sys.path.insert(0, '#{libexec}'); import AppKit, PyObjCTools.AppHelper"
    # Bluetooth: imports only, the radio is not used
    system formula_opt_bin("python@3.14")/"python3.14", "-E", "-s", "-c",
           "import sys; sys.path.insert(0, '#{libexec}'); import CoreBluetooth, dispatch, bleak"
  end
end
