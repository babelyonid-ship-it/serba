---
title: Update GPG keys in place
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: create
documentation_link: "../../../user/project/repository/signed_commits/gpg/#update-a-gpg-key"
work_item: https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265240
categories: [ Repository Services ]
co_create: true
weight: 170
---

In previous versions of GitLab, you couldn't update a GPG key after you added it. To extend an expiration date or add a subkey, you had to remove the key and add it again, which checked every signed commit again.

Now you can add a new version of the same key to update it in place. Commits that are already verified keep their status, even when the subkey that signed them expired later. Commits signed with a subkey that you revoked are marked as unverified. In GitLab Premium and Ultimate, an audit event records the update, unless the new version adds nothing to the key.

Thank you to [José M. Requena Plens](https://gitlab.com/jmrp) for these contributions ([MR 1](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265240), [MR 2](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265298), [MR 3](https://gitlab.com/gitlab-org/gitlab/-/merge_requests/265303)).
