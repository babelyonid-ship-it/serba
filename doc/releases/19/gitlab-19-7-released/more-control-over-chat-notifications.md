---
title: More control over chat notifications
stage: plan
level: secondary
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
documentation_link: "../../../user/project/integrations/gitlab_slack_application/#trigger-notifications-for-reviewer-changes"
work_item: "https://gitlab.com/groups/gitlab-org/-/work_items/5238"
categories: [ Team Planning ]
weight: 50
---

Get more control over what reaches Slack, Mattermost, and other chat integrations:

- Get notified when someone requests a review, requests a review again, or removes a reviewer.
  Turn on the merge request notification event to [receive reviewer change notifications](../../../user/project/integrations/gitlab_slack_application.md#trigger-notifications-for-reviewer-changes).
- Send only the merge request and issue events that match your conditions, like who triggered the event, the action, or the target branch.
  Set these rules with the [event filters in the integrations API](../../../api/project_integrations.md#event-filters).
