---
title: Embed videos and designs in Markdown
tier: [ Free, Premium, Ultimate ]
offering: [ gitlab_com, self_managed, gitlab_dedicated ]
stage: plan
documentation_link: "../../../user/markdown/#embedded-content"
work_item: https://gitlab.com/gitlab-org/gitlab/-/work_items/282443
categories: [ Markdown ]
level: secondary
weight: 50
---

In previous versions of GitLab, you could link only to videos and designs hosted on other sites.

Now you can [embed content from external providers](../../../user/markdown.md#embedded-content) in GitLab Flavored Markdown:

- Use image syntax with a YouTube or Figma URL, or paste the provider's embed code.
- Set the width and height of embedded content.
- Insert embedded content from the [rich text editor](../../../user/rich_text_editor.md#embed-external-content).

Embedded content loads in a browser sandbox.
Some providers load content only when you select it.

On GitLab.com, YouTube and Figma are allowed.
On GitLab Self-Managed and GitLab Dedicated, embedded content is off by default.
Administrators can [turn it on and choose which embed providers to allow](../../../administration/settings/embedded-content.md#choose-embed-providers).
On GitLab Self-Managed, administrators can also add their own providers, like an internal dashboard tool.
