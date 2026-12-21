<script>
import { GlCard } from '@gitlab/ui';
import { CLAUDE_BOUNDARY_LABELS } from '../constants';
import ClaudeAboutCard from './claude_about_card.vue';

export default {
  name: 'ClaudeConfiguration',
  components: {
    ClaudeAboutCard,
    GlCard,
  },
  props: {
    enabled: {
      type: Boolean,
      required: true,
    },
    boundary: {
      type: String,
      required: false,
      default: null,
    },
  },
  computed: {
    // An unknown value gets no row: naming a default here could state a wider access than is stored.
    boundaryLabel() {
      return Object.hasOwn(CLAUDE_BOUNDARY_LABELS, this.boundary)
        ? CLAUDE_BOUNDARY_LABELS[this.boundary]
        : null;
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-5">
    <claude-about-card />

    <section v-if="enabled" aria-labelledby="claude-access-heading" data-testid="claude-access">
      <gl-card body-class="gl-p-0">
        <template #header>
          <h2 id="claude-access-heading" class="gl-heading-5 gl-mb-0">
            {{ s__('AiGovernance|Who can use Claude and what Claude can access') }}
          </h2>
        </template>
        <dl class="gl-m-0">
          <div
            class="gl-flex gl-flex-wrap gl-gap-x-5 gl-gap-y-1 gl-px-5 gl-py-4"
            data-testid="claude-allowed-users"
          >
            <dt class="gl-w-20 gl-shrink-0 gl-font-normal gl-text-subtle">
              {{ s__('AiGovernance|Allowed users') }}
            </dt>
            <dd class="gl-m-0">{{ s__('AiGovernance|Every member of this group') }}</dd>
          </div>
          <div
            v-if="boundaryLabel"
            class="gl-border-t gl-flex gl-flex-wrap gl-gap-x-5 gl-gap-y-1 gl-px-5 gl-py-4"
            data-testid="claude-boundary"
          >
            <dt class="gl-w-20 gl-shrink-0 gl-font-normal gl-text-subtle">
              {{ s__('AiGovernance|Boundary') }}
            </dt>
            <dd class="gl-m-0">{{ boundaryLabel }}</dd>
          </div>
        </dl>
      </gl-card>
    </section>
  </div>
</template>
