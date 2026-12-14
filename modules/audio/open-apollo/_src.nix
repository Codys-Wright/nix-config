# open-apollo's source, shared by the kernel module and the mixer daemon.
# Pinned to main past v2.1.0 for the unreleased Twin X fixes (#91).
{ fetchFromGitHub }:
fetchFromGitHub {
  owner = "rolotrealanis98";
  repo = "open-apollo";
  rev = "418f294a385db9bc6a63371f31b6e1b3ab49dec3";
  hash = "sha256-UuPFP7A/Y0+VQpWHg72s0X5huA329272u7ZVuOAWkLY=";
}
