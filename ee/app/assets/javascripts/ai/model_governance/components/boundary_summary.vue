<script>
import { GlBadge } from '@gitlab/ui';
import { n__, sprintf } from '~/locale';
import {
  RULE_FAMILY,
  RULE_MODEL,
  RULE_PROVENANCE,
  RULE_PROVIDER,
  STATUS_BLOCKED,
} from '../constants';
import { allowedCount } from '../utils';

const PARTS = [
  [
    RULE_PROVENANCE,
    (count) =>
      n__(
        'ModelBoundary|%{count} model excluded by provenance',
        'ModelBoundary|%{count} models excluded by provenance',
        count,
      ),
  ],
  [
    RULE_PROVIDER,
    (count) =>
      n__(
        'ModelBoundary|%{count} model with no allowed provider',
        'ModelBoundary|%{count} models with no allowed provider',
        count,
      ),
  ],
  [
    RULE_FAMILY,
    (count) =>
      n__(
        'ModelBoundary|%{count} model blocked by family',
        'ModelBoundary|%{count} models blocked by family',
        count,
      ),
  ],
  [
    RULE_MODEL,
    (count) =>
      n__(
        'ModelBoundary|%{count} model blocked one by one',
        'ModelBoundary|%{count} models blocked one by one',
        count,
      ),
  ],
];

export default {
  name: 'BoundarySummary',
  components: {
    GlBadge,
  },
  props: {
    results: {
      type: Object,
      required: true,
    },
  },
  computed: {
    allowedText() {
      const total = Object.keys(this.results).length;
      return sprintf(
        n__(
          'ModelBoundary|%{allowed} of %{total} model allowed',
          'ModelBoundary|%{allowed} of %{total} models allowed',
          total,
        ),
        { allowed: allowedCount(this.results), total },
        false,
      );
    },
    parts() {
      const blocked = Object.values(this.results).filter(({ status }) => status === STATUS_BLOCKED);

      return PARTS.map(([rule, message]) => ({
        rule,
        count: blocked.filter((result) => result.rule === rule).length,
        message,
      }))
        .filter(({ count }) => count > 0)
        .map(({ rule, count, message }) => ({
          rule,
          text: sprintf(message(count), { count }, false),
        }));
    },
  },
};
</script>

<template>
  <div
    class="gl-mb-5 gl-flex gl-flex-wrap gl-items-center gl-gap-x-3 gl-gap-y-2 gl-rounded-base gl-border-1 gl-border-solid gl-border-default gl-bg-subtle gl-px-4 gl-py-3"
    data-testid="boundary-summary"
  >
    <gl-badge variant="neutral">{{ allowedText }}</gl-badge>
    <template v-for="(part, index) in parts">
      <span v-if="index > 0" :key="`${part.rule}-dot`" class="gl-text-subtle" aria-hidden="true"
        >&middot;</span
      >
      <span :key="part.rule">{{ part.text }}</span>
    </template>
  </div>
</template>
