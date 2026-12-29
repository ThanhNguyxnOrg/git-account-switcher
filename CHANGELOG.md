# Changelog

## [1.0.1] - 2026-12-05

### Bug Fixes and Performance

- enforce release tag and published package versions ([e77d47c](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/e77d47c0973a1983268db3d9bdabbd15dcfc1b31))

### Other changes

- chore(agent): remove repository-local auto-assign duplication ([c2d5255](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/c2d5255112e3bc553b0d3247ebb217de5a5f6945))
- ci(release): upload packages into centrally managed draft release ([fb06b76](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/fb06b7623ee62145fddd242ded0e83fc32f2f4ee))
- chore: use current GitHub App token input ([d682237](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/d682237686951201f4c082e102af638dc7401020))
- refactor(agent): use shared ThanhNguyxnAgent token action ([b8ab3f5](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/b8ab3f5c9bf6ca6881e696efbde3942520df9fad))
- ci(release): route gswitch assets through central publisher ([4c5bb0a](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/4c5bb0ad5db87d731e7dc496e1377d1a38151530))
- fix(release): pin corrected central asset publisher ([c2621f9](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/c2621f9ee540769b5d5226daaa8fd71735cf212a))
- security(release): pass only the shared Agent App secrets ([25374d1](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/25374d13661aca9cb0fcb9a6b751f5ab84cc00c2))
- fix(release): defer package publishing until release is public ([8721111](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/8721111bdc2141921ede55a302b655ef83b9a1fa))
- feat(release): publish package managers after GitHub release ([84062d2](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/84062d2e951e3019ab0e7d84322aa03251a4be78))
- fix(release): correct package workflow script indentation ([3306cc8](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/3306cc89d411dd82c6cd2e23fe5a3d0e933fa4c1))
- fix(release): keep post-publish metadata workflow focused ([f57c45b](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/f57c45b92d72fb8ddc841a5dcb97e830f7c58dd8))
- feat(release): publish Chocolatey after GitHub release ([09596f7](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/09596f72171977468b601315c072421a2ff98a43))
- chore(release): adopt shared publisher update ([5e30e41](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/5e30e41ab9feb593ff666b7daa5a327eb70ff95b))
- chore(release): pin current shared publisher ([54cd06c](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/54cd06c75ef9cfd2c349b06e1898cb92a0d6f29f))
- ci: read GitHub App ID from organization variable directly ([92b08ef](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/92b08ef85814bee67ac6eb4d4062172d2dfbf14b))
- ci: read GitHub App ID from organization variable ([f3d13f4](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/f3d13f44c07bccd2270205c3e0d013779c3bb796))
- ci: read GitHub App ID from organization variable ([40c4b75](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/40c4b75dfe4900b9735cdc4be6ad46b495c6e99b))
- ci: use organization variable for App ID ([ec99d20](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/ec99d2061cd0f2a4265acebad1b4b86206ff975e))
- docs(ci): clarify App ID comes from vars ([b28a8fc](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/b28a8fceafebe73a471868ca0c2f5714e1a2bbb8))
- chore(release): pin release publisher to release-v1 tag ([b7010a2](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/b7010a276dca5084adb5989cfdbc79350db9390e))
- ci: follow ci-v1/agent-v1 tags and group Dependabot (#1) ([67f7ee1](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/67f7ee11f020af2c42529fedce79f8d50525a24a))
- Preserve user-owned Git helpers and aliases across uninstall ([ea96e57](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/ea96e57dd78daea41fb648ac109fd4a25932c339))
- chore(deps): bump the github-actions group across 1 directory with 3 updates (#3) ([7ba3f60](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/7ba3f6064edd11f2ab7567b9acaa1fe5cbdd9e02))
- docs: verify pinned installers before running them ([104e04b](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/104e04b7d057f15991fb7dbde2f3ab1dff236169))
- test: read expected version from the CLI sources (#8) ([d0db1ab](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/d0db1abb09519439acc9a9715dbb901b77ddef52))

## [1.1.0] - 2026-12-12

### Features

- fix SSH/GPG signing, add optional per-account ssh_key, and harden security ([d3c3798](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/d3c3798eb00b91d2964e0dd7c04f401933c0651a))

### Bug Fixes and Performance

- avoid Bash 3.2 backslash parameter substitution in build_ssh_command ([2151a4c](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/2151a4cd1e3da7dde67322308e1f33b756795ca8))
- override gpg.format to openpgp in local/bind, trim key fields, and expand ~\ paths ([7e2a540](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/7e2a54096839c89d2f547dc72a9a2703ea2a947a))
- normalize inline sk-ssh/ecdsa signing keys with key:: and harden test assertions ([d5145b9](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/d5145b98e8738e774eb6b4f7573db8bc7aba545d))

### Other changes

- chore: gswitch v1.0.1 ([af413c3](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/af413c37dd7deb306984c97fcca7adef0a9b7f57))
- chore: gswitch v1.0.1 ([da475c9](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/da475c9480ff6f1aec1ee3a836aeb134897ca3c0))
- fix(ci): ensure macOS Bash 3.2 compatibility and fix SwitcherPs1 var in test-all.ps1 ([bc30d2a](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/bc30d2a74a284c5faf15fd9f32ab91dc4e8b21d7))

## [1.1.1] - 2026-12-18

### Other changes

- chore: gswitch v1.1.0 ([4f470c8](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/4f470c8325bfe930c62206be619f77ab36de562f))
- chore: gswitch v1.1.0 ([bc5873d](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/bc5873db2a3e52b206d4d20021cb24057ee45c0a))
- fix(ci): run package smoke after manifest sync (#12) ([b7126c6](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/b7126c6fe8d2a8296cee851f3d3008b771ba6810))

## [1.1.2] - 2026-12-29

### Bug Fixes and Performance

- warn on includeIf conflicts and add gswitch repair ([665fd79](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/665fd79e247f772bed109f70ed0021dedb42a0c9))

### Other changes

- chore: gswitch v1.1.1 ([85a186e](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/85a186e79826aa27c390d5c40590f463a974565f))
- chore: gswitch v1.1.1 ([84efcac](https://github.com/ThanhNguyxnOrg/git-account-switcher/commit/84efcac2a7aac5308164f566d59cfac5d4033a69))

