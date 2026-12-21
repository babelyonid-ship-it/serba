<script>
import { GlToastMixin } from '@gitlab/ui';
import { STATUS_OPEN } from '~/issues/constants';
import { fetchPolicies } from '~/lib/graphql';
import { s__ } from '~/locale';
import { findIterationWidget } from '~/work_items/utils';
import { EDIT_TRIGGER_CELL } from '~/work_items/table/constants';
import CellListboxEditor from '~/work_items/table/components/editable_cell/cell_listbox_editor.vue';
import WorkItemEditableCell from '~/work_items/table/components/editable_cell/work_item_editable_cell.vue';
import IssueIteration from 'ee/boards/components/issue_iteration.vue';
import { getIterationPeriod, groupOptionsByIterationCadences } from 'ee/iterations/utils';
import groupIterationsQuery from 'ee/sidebar/queries/group_iterations.query.graphql';
import projectIterationsQuery from 'ee/work_items/graphql/project_iterations.query.graphql';

const toOption = (iteration) => ({
  value: iteration.id,
  text: getIterationPeriod(iteration),
  title: iteration.title,
});

export default {
  name: 'WorkItemIterationCell',
  components: {
    CellListboxEditor,
    IssueIteration,
    WorkItemEditableCell,
  },
  mixins: [GlToastMixin],
  inject: {
    isGroup: {
      default: false,
    },
    rootPageFullPath: {},
  },
  props: {
    item: {
      type: Object,
      required: true,
    },
  },
  apollo: {
    availableIterations: {
      query() {
        return this.isGroup ? groupIterationsQuery : projectIterationsQuery;
      },
      fetchPolicy: fetchPolicies.NO_CACHE,
      variables() {
        return {
          fullPath: this.rootPageFullPath,
          title: this.searchTerm ? `"${this.searchTerm}"` : '',
          state: STATUS_OPEN,
        };
      },
      skip() {
        return this.searchTerm === null;
      },
      update(data) {
        return data.namespace?.attributes?.nodes ?? [];
      },
      error() {
        this.$toast.show(
          s__('WorkItem|Something went wrong when fetching iterations. Please try again.'),
        );
      },
    },
  },
  data() {
    return {
      searchTerm: null,
      availableIterations: [],
    };
  },
  computed: {
    iterationWidget() {
      return findIterationWidget(this.item);
    },
    canEdit() {
      return Boolean(this.iterationWidget);
    },
    iteration() {
      return this.iterationWidget?.iteration;
    },
    iterationOptions() {
      return this.iteration ? [toOption(this.iteration)] : [];
    },
    iterationItems() {
      return groupOptionsByIterationCadences(this.availableIterations);
    },
    isLoading() {
      return this.$apollo.queries.availableIterations.loading;
    },
  },
  methods: {
    search(term) {
      this.searchTerm = term;
    },
    iterationInput(iterationId) {
      if ((iterationId ?? null) === (this.iteration?.id ?? null)) return null;
      return { iterationWidget: { iterationId } };
    },
    async submit(iterationId, { save, cancel }) {
      await save(this.iterationInput(iterationId));
      cancel();
      this.search('');
    },
  },
  EDIT_TRIGGER_CELL,
};
</script>

<template>
  <work-item-editable-cell
    :item="item"
    :can-edit="canEdit"
    :edit-trigger="$options.EDIT_TRIGGER_CELL"
    :saving-text="s__('WorkItem|Saving iteration')"
    :error-message="s__('WorkItem|Something went wrong while updating the iteration.')"
    class="gl-w-full gl-overflow-hidden gl-px-4 gl-py-3"
    data-testid="cell-iteration"
  >
    <template #display>
      <issue-iteration
        v-if="iteration"
        :iteration="iteration"
        class="!gl-cursor-pointer"
        data-testid="iteration-value"
      />
      <span v-else class="gl-h-5"></span>
    </template>

    <template #editor="editor">
      <cell-listbox-editor
        :items="iterationItems"
        :selected-options="iterationOptions"
        :searching="isLoading"
        :is-saving="editor.isSaving"
        :header-text="__('Select iteration')"
        :reset-button-label="s__('WorkItem|Clear')"
        :no-results-text="s__('WorkItem|No matching results')"
        data-testid="iteration-listbox"
        @search="search"
        @submit="submit($event, editor)"
      >
        <template #toggle="{ accessibilityAttributes, pickedOptions }">
          <div
            role="button"
            tabindex="0"
            class="gl-flex gl-h-5 gl-w-full gl-min-w-0 gl-cursor-pointer gl-items-center gl-text-left gl-text-sm"
            v-bind="accessibilityAttributes"
          >
            <span v-if="pickedOptions.length" class="gl-truncate" data-testid="toggle-iteration">
              {{ pickedOptions[0].text }}
            </span>
          </div>
        </template>
        <template #list-item="{ item: option }">
          <div>{{ option.text }}</div>
          <div v-if="option.title" class="gl-text-subtle">{{ option.title }}</div>
        </template>
      </cell-listbox-editor>
    </template>
  </work-item-editable-cell>
</template>
