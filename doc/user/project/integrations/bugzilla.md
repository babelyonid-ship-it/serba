---
stage: Plan
group: Work Items
info: To determine the technical writer assigned to the Stage/Group associated with this page, see <https://handbook.gitlab.com/handbook/marketing/product-and-technical-marketing/technical-writing/#assignments>
title: Bugzilla
description: Configure the Bugzilla integration to link a GitLab project to a Bugzilla issue tracker and reference Bugzilla issues in GitLab.
---

{{< details >}}

- Tier: Free, Premium, Ultimate
- Offering: GitLab.com, GitLab Self-Managed, GitLab Dedicated

{{< /details >}}

[Bugzilla](https://www.bugzilla.org/) is a web-based general-purpose bug tracking system and testing
tool.

You can configure Bugzilla as an
[external issue tracker](../../../integration/external-issue-tracker.md) in GitLab.

To turn on the Bugzilla integration in a project:

1. In the top bar, select {{< ui text="Search or go to" >}} and find your project.
1. In the left sidebar, select {{< ui text="Settings" >}} > {{< ui text="Integrations" >}}.
1. Select **Bugzilla**.
1. Under {{< ui text="Enable integration" >}}, select the {{< ui text="Active" >}} checkbox.
1. Fill in the required fields:

   - {{< ui text="Project URL" >}}: The URL to the project in Bugzilla.
     For example, for a product named "Fire Tanuki":
     `https://bugzilla.example.org/describecomponents.cgi?product=Fire+Tanuki`.
   - {{< ui text="IssueTracker|Issue URL" >}}: The URL to view an issue in the Bugzilla project.
     The URL must contain `:id`. GitLab replaces `:id` with the issue number (for example,
     `https://bugzilla.example.org/show_bug.cgi?id=:id`, which becomes
     `https://bugzilla.example.org/show_bug.cgi?id=123`).
   - {{< ui text="IssueTracker|New issue URL" >}}: The URL to create a new issue in the linked Bugzilla project.
     For example, for a project named "My Cool App":
     `https://bugzilla.example.org/enter_bug.cgi#h=dupes%7CMy+Cool+App`.

1. Optional. Select {{< ui text="Test settings" >}}.
1. Select {{< ui text="Save changes" >}}.

After you configure and turn on Bugzilla, a link appears on the GitLab
project pages. This link takes you to the appropriate Bugzilla project.

You can also turn off [GitLab internal issue tracking](../issues/_index.md) in this project.
For more information about the steps and consequences of turning off GitLab issues, see:

- [Change project visibility](../../public_access.md#change-project-visibility).
- [Configure project features and permissions](../settings/_index.md#configure-project-features-and-permissions).

## Reference Bugzilla issues in GitLab

You can reference issues in Bugzilla using:

- `#<ID>`, where `<ID>` is a number (for example, `#143`).
- `<PROJECT>-<ID>` (for example, `API_32-143`) where:
  - `<PROJECT>` starts with a capital letter, followed by capital letters, numbers, or underscores.
  - `<ID>` is a number.

The `<PROJECT>` part is ignored in links, which always point to the address specified in {{< ui text="IssueTracker|Issue URL" >}}.

Use the longer format (`<PROJECT>-<ID>`) if you have both internal and external issue
trackers turned on. If you use the shorter format, and an issue with the same ID exists in the
internal issue tracker, the internal issue is linked.

## Troubleshooting

For recent integration webhook deliveries, check the integration webhook logs.
