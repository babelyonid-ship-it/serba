<script>
import { GlFormGroup } from '@gitlab/ui';
// eslint-disable-next-line no-restricted-imports
import { mapState, mapActions, mapGetters } from 'vuex';
import { __, s__ } from '~/locale';
import { getParameterByName } from '~/lib/utils/url_utility';
import TagSearch from './tag_search.vue';
import TagCreate from './tag_create.vue';

export default {
  name: 'TagFieldNew',
  components: {
    GlFormGroup,
    TagSearch,
    TagCreate,
  },
  data() {
    return { id: 'release-tag-name', newTagName: '', isInputDirty: false };
  },
  computed: {
    ...mapState('editNew', ['release']),
    ...mapGetters('editNew', ['validationErrors', 'isSearching', 'isCreating']),
    title() {
      return this.isCreating ? s__('Release|Create tag') : __('Tags');
    },
    showTagNameValidationError() {
      return this.isInputDirty && !this.validationErrors.tagNameValidation.isValid;
    },
    tagFeedback() {
      return this.validationErrors.tagNameValidation.validationErrors[0];
    },
    buttonText() {
      return this.release?.tagName || s__('Release|Search or create tag name');
    },
  },
  mounted() {
    const selectedTagName = getParameterByName('tag_name');
    this.newTagName = selectedTagName || this.release?.tagName || '';
    this.updateReleaseTagName(this.newTagName);
  },
  methods: {
    ...mapActions('editNew', [
      'setSearching',
      'setCreating',
      'setNewTag',
      'setExistingTag',
      'updateReleaseTagName',
      'fetchTagNotes',
    ]),
    startCreate(query) {
      this.newTagName = query;
      this.setCreating();
    },
    selected(tag) {
      this.updateReleaseTagName(tag);

      if (this.isSearching) {
        this.fetchTagNotes(tag);
        this.setExistingTag();
        this.newTagName = '';
      } else {
        this.setNewTag();
      }

      this.$refs.tagSearch.close();
    },
    markInputAsDirty() {
      this.isInputDirty = true;
    },
  },
};
</script>
<template>
  <div class="row">
    <gl-form-group
      class="gl-col-md-4 gl-col-sm-10"
      :label="__('Tag name')"
      :label-for="id"
      :optional-text="__('(required)')"
      :state="!showTagNameValidationError"
      :invalid-feedback="tagFeedback"
      optional
    >
      <tag-search
        ref="tagSearch"
        v-model="newTagName"
        :toggle-id="id"
        :toggle-text="buttonText"
        :header-text="title"
        @create="startCreate"
        @select="selected"
        @hidden.once="markInputAsDirty"
      >
        <template #create>
          <tag-create v-model="newTagName" @create="selected(newTagName)" @cancel="setSearching" />
        </template>
      </tag-search>
    </gl-form-group>
  </div>
</template>
