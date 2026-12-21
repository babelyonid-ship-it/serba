---
title: Custom review instructions for subgroups
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: ai_coding
documentation_link: "../../../user/duo_agent_platform/customize/review_instructions#configure-custom-review-instructions-for-a-group"
work_item: https://gitlab.com/groups/gitlab-org/-/work_items/22329
categories: [ DAP Code Review ]
level: secondary
---

In previous versions of GitLab, you could add custom review instructions for a top-level group, not a subgroup.
To set instructions for a subgroup, you had to copy the same `.gitlab/duo/mr-review-instructions.yaml` file into every project,
and update every copy when a rule changed.

Now, if you have the Owner role for a subgroup, you can add instructions for it by selecting a source project.
When GitLab Duo reviews a merge request, it combines instructions from each parent group, the subgroup, and the project.
Subgroup instructions add to the instructions from parent groups and never replace them.

You can now [exclude merge requests from automatic reviews](../../../user/duo_agent_platform/flows/foundational_flows/code_review/_index.md#exclude-merge-requests-for-a-group) for a subgroup the same way.

Both Code Review Flow and GitLab Duo Code Review support subgroup custom instructions.
