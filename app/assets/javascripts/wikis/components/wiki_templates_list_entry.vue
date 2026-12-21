<script>
import { GlButton, GlLink, GlTooltipDirective } from '@gitlab/ui';
import { s__ } from '~/locale';
import { joinPaths, mergeUrlParams } from '~/lib/utils/url_utility';

export default {
  name: 'WikiTemplatesListEntry',
  components: {
    GlButton,
    GlLink,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: ['canCreate', 'newFromTemplateUrl'],
  props: {
    page: {
      type: Object,
      required: true,
    },
  },
  computed: {
    isDirectory() {
      return this.page.children.length > 0;
    },
    pageTitle() {
      if (this.page.title === 'home') return s__('Wiki|Home');
      return this.page.title;
    },
    editUrl() {
      return joinPaths(this.page.path, 'edit');
    },
    createFromTemplateUrl() {
      return mergeUrlParams({ selected_template_slug: this.page.slug }, this.newFromTemplateUrl);
    },
  },
};
</script>

<template>
  <li v-if="isDirectory" dir="auto" data-testid="wiki-directory-content">
    <div class="gl-flex gl-items-center">
      <gl-link
        :href="page.path"
        :data-qa-page-name="page.title"
        class="gl-str-truncated"
        data-testid="wiki-dir-page-link"
      >
        {{ page.title }}
      </gl-link>
    </div>
    <ul class="!gl-pl-5">
      <wiki-templates-list-entry v-for="child in page.children" :key="child.slug" :page="child" />
    </ul>
  </li>
  <li v-else>
    <div class="gl-flex gl-items-center gl-justify-between gl-gap-5">
      <div class="gl-flex gl-w-full gl-items-baseline gl-gap-5">
        <div class="gl-flex gl-grow gl-items-baseline gl-gap-2">
          <gl-link :href="page.path" :data-qa-page-name="page.slug" data-testid="wiki-page-link">
            {{ pageTitle }}
          </gl-link>
        </div>
      </div>
      <template v-if="canCreate">
        <gl-button
          v-gl-tooltip
          category="tertiary"
          icon="pencil"
          size="small"
          :href="editUrl"
          :title="s__('Wiki|Edit template')"
          :aria-label="s__('Wiki|Edit template')"
          data-testid="wiki-template-edit-button"
        />
        <gl-button
          v-gl-tooltip
          size="small"
          :href="createFromTemplateUrl"
          :title="s__('Wiki|Create a new wiki page using this template')"
          class="gl-w-4/20"
          data-testid="wiki-template-create-button"
        >
          {{ s__('Wiki|Create from template') }}
        </gl-button>
      </template>
    </div>
  </li>
</template>
