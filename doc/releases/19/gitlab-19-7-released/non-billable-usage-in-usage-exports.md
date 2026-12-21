---
title: Non-billable usage in usage data exports
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: fulfillment
documentation_link: "../../../subscriptions/gitlab_credits_dashboard/#export-usage-data"
work_item: "https://gitlab.com/gitlab-org/customers-gitlab-com/-/work_items/19770"
categories: [ Consumables Cost Management ]
level: secondary
---

In previous versions of GitLab, your usage data export left out non-billable usage, such as usage covered by a promotion.
The export could show less usage than the GitLab Credits dashboard in GitLab.

Usage data exports now include non-billable usage:

- The daily summary file has a column for each non-billable reason: promotion, beta, and other.
- The usage events file lists non-billable events, and shows whether each event was billed and, if not, why.

The total credits column still counts billed usage only.
The new columns sit between existing columns, so update any script that reads columns by position.

This applies to exports from the GitLab Credits dashboard and the Flex dashboard, both in the Customers Portal.

For more information, see [export usage data](../../../subscriptions/gitlab_credits_dashboard.md#export-usage-data).
