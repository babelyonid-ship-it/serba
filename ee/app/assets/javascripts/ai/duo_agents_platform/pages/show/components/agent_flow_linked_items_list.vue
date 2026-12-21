<script>
import { GlAvatar, GlAvatarLink, GlBadge, GlIcon, GlLink, GlSprintf } from '@gitlab/ui';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';
import AgentStatusBadge from 'ee/ai/shared/widgets/agent_status_badge.vue';
import { openLinkedItemRoute } from 'ee/ai/duo_agents_platform/utils/linked_items';

export default {
  name: 'AgentFlowLinkedItemsList',
  components: {
    AgentStatusBadge,
    CiIcon,
    GlAvatar,
    GlAvatarLink,
    GlBadge,
    GlIcon,
    GlLink,
    GlSprintf,
  },
  props: {
    rows: {
      type: Array,
      required: true,
    },
  },
  methods: {
    onItemClick(event, item) {
      openLinkedItemRoute(event, item, this.$router);
    },
    authorId(author) {
      return getIdFromGraphQLId(author.id);
    },
  },
};
</script>
<template>
  <div class="gl-flex gl-flex-col gl-gap-3">
    <div v-for="row in rows" :key="row.id" :data-testid="row.id">
      <h3
        class="gl-my-0 gl-block gl-rounded-base gl-bg-strong gl-px-3 gl-py-2 gl-text-sm gl-font-semibold gl-text-heading"
      >
        {{ row.label }}
      </h3>
      <ul class="gl-m-0 gl-list-none gl-p-0">
        <li
          v-for="item in row.items"
          :key="item.id"
          class="gl-border-b gl-py-2 last:gl-border-b-0"
          data-testid="linked-item"
        >
          <div class="gl-flex gl-min-w-0 gl-gap-3 gl-rounded-base gl-p-3">
            <gl-icon :name="item.icon" class="gl-mt-1 gl-shrink-0" />
            <div class="gl-flex gl-min-w-0 gl-grow gl-flex-col gl-gap-1">
              <div class="gl-flex gl-min-w-0 gl-items-start gl-justify-between gl-gap-3">
                <gl-link
                  :href="item.href"
                  class="gl-min-w-0 gl-break-words gl-font-semibold gl-leading-20 gl-text-default"
                  @click="onItemClick($event, item)"
                >
                  {{ item.title || item.text }}
                </gl-link>
                <component
                  :is="item.status.is"
                  v-if="item.status"
                  v-bind="item.status.props"
                  class="gl-shrink-0"
                  data-testid="linked-item-status"
                >
                  {{ item.status.text }}
                </component>
              </div>
              <div
                v-if="item.reference || item.author"
                class="gl-flex gl-flex-wrap gl-items-center gl-gap-2 gl-text-sm gl-text-subtle"
              >
                <span v-if="item.reference">{{ item.reference }}</span>
                <span v-if="item.reference && item.author" aria-hidden="true">&middot;</span>
                <span
                  v-if="item.author"
                  class="gl-inline-flex gl-items-center gl-gap-2"
                  data-testid="linked-item-author"
                >
                  <gl-sprintf :message="item.authorMessage">
                    <template #author>
                      <gl-avatar-link
                        :href="item.author.webPath"
                        :data-user-id="authorId(item.author)"
                        class="js-user-link gl-inline-flex gl-items-center gl-gap-2 gl-text-default"
                      >
                        <gl-avatar
                          :src="item.author.avatarUrl"
                          :alt="''"
                          :size="16"
                          class="gl-shrink-0"
                        />
                        {{ item.author.name }}
                      </gl-avatar-link>
                    </template>
                  </gl-sprintf>
                </span>
              </div>
            </div>
          </div>
        </li>
      </ul>
    </div>
  </div>
</template>
