---
title: ポスト量子SSHキー
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: software_supply_chain_security
documentation_link: "../../../user/ssh/#supported-ssh-key-types"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/605614
categories: [ System Access ]
level: secondary
---

以前のバージョンのGitLabでは、RSA、ECDSA、Ed25519などの古典的なアルゴリズムに基づくSSHキーのみを使用できました。
将来的に十分な性能を持つ量子コンピューターが登場した場合、これらのアルゴリズムは解読される可能性があります。

`ssh-mldsa44-ed25519`キーを追加できるようになりました。このキーは、ポスト量子アルゴリズムML-DSA-44とEd25519を組み合わせたものです。このキーを使用して、以下の操作が可能です。

- SSH経由でのプッシュおよびプル。
- コミットへの署名。
- グループのSSH認証局キーとして使用（GitLab.com PremiumおよびUltimate）。

キーを生成するには、OpenSSH 10.6以降を使用して`ssh-keygen -t mldsa44-ed25519`を実行してください。

GitLab Self-ManagedおよびGitLab Dedicatedでは、管理者がSSHキー制限設定でこのキータイプを許可または禁止できます。
このキータイプはFIPSモードでは使用できません。
