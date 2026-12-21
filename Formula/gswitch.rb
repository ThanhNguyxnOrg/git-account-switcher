class Gswitch < Formula
  desc "Fast multi-account GitHub and Git identity switcher"
  homepage "https://github.com/ThanhNguyxnOrg/git-account-switcher"
  url "https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/download/v1.1.1/gswitch-v1.1.1.tar.gz"
  sha256 "3a655581d290299dbe70f336a1fec31b8756ee97f5384721c7c9fc084cfab268"
  license "MIT"
  def install
    bin.install "bin/git-account-switcher", "bin/gswitch", "bin/switch-git"
  end
end
