---
title: Clearer reservation tracking in GitLab Flex
tier: [ Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: fulfillment
documentation_link: "../../../subscriptions/gitlab_flex_dashboard/#view-daily-usage-by-capability"
work_item: "https://gitlab.com/gitlab-org/customers-gitlab-com/-/work_items/20125"
categories: [ Consumables Cost Management ]
level: secondary
---

In previous versions of GitLab, the consumption chart on the GitLab Flex month overview page labeled usage from your reservation as **Monthly reservation**.
That label read like the reservation itself.
In a partial month, the **Total monthly reservation** line also showed the full reserved amount, not the prorated amount you receive.

The chart now:

- Names the series **Credits used from reservation** on credit capability tabs, and **Seats used from reservation** on the **GitLab Seats** tab.
- Draws the **Total monthly reservation** line for credit capabilities at the prorated amount, matching the **Reservations** tab.
  Seats are not prorated, so the seats line is unchanged.

For more information, see [view daily usage by capability](../../../subscriptions/gitlab_flex_dashboard.md#view-daily-usage-by-capability).
