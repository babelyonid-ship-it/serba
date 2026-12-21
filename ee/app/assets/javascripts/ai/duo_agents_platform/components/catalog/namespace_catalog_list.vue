<script>
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import AiCatalogItemTypeDropdown from 'ee/ai/catalog/components/ai_catalog_item_type_dropdown.vue';
import { getItemTypeFilter } from 'ee/ai/catalog/utils';

export default {
  name: 'NamespaceCatalogList',
  components: {
    AiCatalogItemTypeDropdown,
  },
  mixins: [glFeatureFlagsMixin()],
  computed: {
    selectedType() {
      return getItemTypeFilter(this.$route.query.type, {
        skillsEnabled: Boolean(this.glFeatures.aiCatalogSkills),
      });
    },
  },
  methods: {
    onSelectType(type) {
      this.$router.push({ query: { ...this.$route.query, type } });
    },
  },
};
</script>

<template>
  <div class="gl-mt-5">
    <ai-catalog-item-type-dropdown :value="selectedType" @select="onSelectType" />
  </div>
</template>
