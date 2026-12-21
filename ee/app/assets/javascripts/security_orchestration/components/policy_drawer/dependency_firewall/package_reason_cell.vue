<script>
import { GlIcon, GlLink } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import { externalRedirectPath } from '~/lib/utils/path_helpers/routes';

export default {
  name: 'PackageReasonCell',
  components: { GlIcon, GlLink },
  props: {
    name: { type: String, required: true },
    version: { type: String, required: true },
    reason: { type: String, required: false, default: '' },
    referenceLink: { type: String, required: false, default: '' },
  },
  computed: {
    referenceLinkLabel() {
      return sprintf(
        s__('DependencyFirewall|Reference link for %{name} %{version}'),
        { name: this.name, version: this.version },
        false,
      );
    },
    referenceLinkHref() {
      return externalRedirectPath({ url: this.referenceLink });
    },
  },
};
</script>

<template>
  <span class="gl-inline-flex gl-items-center gl-gap-2">
    <span v-if="reason" data-testid="package-reason">{{ reason }}</span>
    <span v-else class="gl-text-subtle" data-testid="package-reason">{{ __('None') }}</span>
    <gl-link
      v-if="referenceLink"
      :href="referenceLinkHref"
      :aria-label="referenceLinkLabel"
      target="_blank"
      data-testid="package-reference-link"
    >
      <gl-icon name="external-link" :size="14" />
    </gl-link>
  </span>
</template>
