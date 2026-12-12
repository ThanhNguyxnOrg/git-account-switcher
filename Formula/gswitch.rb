class Gswitch < Formula
  desc "Fast multi-account GitHub and Git identity switcher"
  homepage "https://github.com/ThanhNguyxnOrg/git-account-switcher"
  url "https://github.com/ThanhNguyxnOrg/git-account-switcher/releases/download/v1.1.0/gswitch-v1.1.0.tar.gz"
  sha256 "3675c4182cf341931b0d1a92bda1b0b806c6b1e918785c6a847554bbcb92f8bb"
  license "MIT"
  def install
    bin.install "bin/git-account-switcher", "bin/gswitch", "bin/switch-git"
  end
end
