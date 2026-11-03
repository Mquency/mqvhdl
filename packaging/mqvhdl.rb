class Mqvhdl < Formula
  desc "VHDL workflow with code generation, regression testing, and waveform management"
  homepage "https://github.com/mquency/mqvhdl"
  url "https://github.com/mquency/mqvhdl/archive/refs/tags/v0.4.0.tar.gz"
  sha256 "REPLACE_WITH_TARBALL_SHA256" # shasum -a 256 <tarball>
  license "MIT"

  # mqvhdl needs bash >= 4.2; macOS /bin/bash is 3.2.
  depends_on "bash"
  depends_on "ghdl"
  depends_on "gtkwave"
  depends_on "python" # python3 is used by `generate` and `add`.

  def install
    bin.install "mqvhdl"
    doc.install "README.md"
    bash_completion.install "completions/mqvhdl.bash" => "mqvhdl"
    zsh_completion.install "completions/_mqvhdl"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/mqvhdl --version")
    assert_path_exists bash_completion/"mqvhdl"
    assert_path_exists zsh_completion/"_mqvhdl"
  end
end
