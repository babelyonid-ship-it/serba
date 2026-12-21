---
title: Set daily credit caps for users
tier: [ Premium, Ultimate ]
offering: [ gitlab_com ]
stage: fulfillment
documentation_link: "../../../subscriptions/gitlab_credits_dashboard/#set-daily-user-caps"
work_item: "https://gitlab.com/gitlab-org/gitlab/-/merge_requests/272630"
categories: [ Consumables Cost Management ]
level: secondary
---

In previous versions of GitLab, you could only set a monthly cap on the GitLab Credits a user consumes.

Now you can set a daily cap on the **Credit caps** page:

- A default daily cap applies to all users, and daily cap overrides apply to specific users.
- A daily cap counts all credits the user consumes that day, including their included credits.
- A user who reaches their daily cap cannot use credit-based features until usage resets at 00:00 UTC.

The monthly cap still applies.
Whichever cap the user reaches first blocks them.
