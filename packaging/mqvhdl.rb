class Mqvhdl < Formula
  desc "VHDL workflow with code generation, regression testing, and waveform management"
  homepage "https://github.com/mquency/mqvhdl"
  url "https://github.com/mquency/mqvhdl/releases/download/v0.5.0/mqvhdl-0.5.0.tar.gz"
  sha256 "81644064654efa27095d645b1d4c3b6637597e1be7a6624c248b2e6d7c679b1b"
  license "MIT"

  # mqvhdl needs bash >= 4.2; macOS /bin/bash is 3.2.
  depends_on "bash"
  depends_on "ghdl"
  depends_on "gtkwave"
  depends_on "python" # Python's standard library powers the TUI and generators.

  def install
    bin.install "mqvhdl"
    lib.install "libexec/mqvhdl"
    (pkgshare/"tui").mkpath
    (pkgshare/"tui").install "tui/main.py"
    (pkgshare/"tui"/"mqvhdl").mkpath
    Dir["tui/mqvhdl/*.py"].each { |file| (pkgshare/"tui"/"mqvhdl").install file }
    man1.install "man/mqvhdl.1"
    doc.install "README.md"
    doc.install "CHANGELOG.md"
    doc.install "LICENSE"
    (doc/"docs").install "docs/"
    bash_completion.install "completions/mqvhdl.bash" => "mqvhdl"
    zsh_completion.install "completions/_mqvhdl"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/mqvhdl --version")
    assert_path_exists lib/"mqvhdl/modules/generate.sh"
    assert_path_exists pkgshare/"tui/mqvhdl/app.py"
    assert_path_exists man1/"mqvhdl.1"
    assert_path_exists bash_completion/"mqvhdl"
    assert_path_exists zsh_completion/"_mqvhdl"
  end
end
