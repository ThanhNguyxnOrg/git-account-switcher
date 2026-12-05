class Gswitch < Formula
  desc "Fast multi-account GitHub and Git identity switcher"
  homepage "https://github.com/ThanhNguyxnOrg/git-account-switcher"
  url "https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/download/v1.0.1/gswitch-v1.0.1.tar.gz"
  sha256 "f5daa8ed3cef3ad1007516ea43c9e6dd8070e4af518c6e2b5f3bfab596a02d23"
  license "MIT"
  def install
    bin.install "bin/git-account-switcher", "bin/gswitch", "bin/switch-git"
  end
end
