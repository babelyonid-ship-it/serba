---
title: Post-quantum SSH keys
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../user/ssh/#supported-ssh-key-types"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/605614
categories: [ System Access ]
level: secondary
---

In previous versions of GitLab, you could only use SSH keys based on classical algorithms, such as RSA, ECDSA, and Ed25519.
A sufficiently powerful quantum computer could break these algorithms in the future.

You can now add `ssh-mldsa44-ed25519` keys, which combine the post-quantum ML-DSA-44 algorithm with Ed25519. You can use these keys to:

- Push and pull over SSH.
- Sign commits.
- Act as SSH certificate authority keys for groups (GitLab.com Premium and Ultimate).

To generate a key, use OpenSSH 10.6 or later and run `ssh-keygen -t mldsa44-ed25519`.

On GitLab Self-Managed and GitLab Dedicated, administrators can allow or forbid this key type in the SSH key restriction settings.
This key type is not available in FIPS mode.
