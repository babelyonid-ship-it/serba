---
title: Usage reports for offline instances
tier: [ Premium, Ultimate ]
offering: [ self_managed ]
stage: fulfillment
documentation_link: "../../../administration/license_usage/#usage-report"
work_item: "https://gitlab.com/gitlab-org/gitlab/-/merge_requests/272049"
categories: [ Consumables Cost Management ]
level: secondary
---

Offline instances can't send usage data to GitLab, so you upload a usage report instead.
In previous versions of GitLab, the usage report export was off by default and not ready for production use.

The usage report export is now on by default for instances activated with an offline license or a license file.
Each month, export the report from **Admin** > **Subscription**, then upload it to the Customers Portal by the second working day after the month ends.

The report is a JSON file with daily usage totals and the highest billable user count for each day.
It contains no usernames, email addresses, or user IDs.

This feature is in beta.

For more information, see [usage report](../../../administration/license_usage.md#usage-report).
