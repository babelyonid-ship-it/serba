<script>
import { GlButton, GlCollapse, GlIcon, GlSkeletonLoader, GlSprintf } from '@gitlab/ui';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { __, s__ } from '~/locale';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import SafeHtml from '~/vue_shared/directives/safe_html';
import descriptionVersionDiffQuery from '../../graphql/notes/description_version_diff.query.graphql';
import { getChangedDiffLines } from '../../utils/description_diff';

/**
 * Shows how answering a Duo question changed the work item description. The diff comes from the
 * system note the description update created, and is fetched only once it is first expanded.
 */
export default {
  name: 'DuoQuestionDescriptionDiff',
  directives: {
    SafeHtml,
  },
  components: {
    GlButton,
    GlCollapse,
    GlIcon,
    GlSkeletonLoader,
    GlSprintf,
  },
  props: {
    noteId: {
      type: String,
      required: true,
    },
  },
  emits: ['error'],
  data() {
    return {
      isExpanded: false,
      hasFetchedDiff: false,
      diff: null,
    };
  },
  apollo: {
    diff: {
      query: descriptionVersionDiffQuery,
      variables() {
        return { noteId: this.noteId };
      },
      skip() {
        return !this.isExpanded;
      },
      update(data) {
        return data?.note?.systemNoteMetadata?.descriptionVersion?.diff ?? null;
      },
      result() {
        this.hasFetchedDiff = true;
      },
      // Collapsed again, so a failed fetch doesn't read as changes that are gone, and expanding retries.
      error(error) {
        Sentry.captureException(error);
        this.isExpanded = false;
        this.$emit(
          'error',
          __('Something went wrong while fetching description changes. Please try again.'),
        );
      },
    },
  },
  computed: {
    // Activity keeps the full diff, so the card shows only what this answer changed.
    changedDiff() {
      return this.diff ? getChangedDiffLines(this.diff) : null;
    },
    // Covers the first expand too, before the query has started.
    isLoading() {
      return this.$apollo.queries.diff.loading || !this.hasFetchedDiff;
    },
    toggleLabel() {
      return this.isExpanded
        ? s__('WorkItemDuoQuestion|Hide changes')
        : s__('WorkItemDuoQuestion|Show changes');
    },
    diffId() {
      return `duo-question-description-diff-${getIdFromGraphQLId(this.noteId)}`;
    },
  },
};
</script>

<template>
  <div>
    <div class="gl-flex gl-flex-wrap gl-items-center gl-gap-3 gl-py-2 gl-text-sm">
      <gl-icon name="doc-text" variant="subtle" />
      <span data-testid="duo-question-description-diff-note">
        <gl-sprintf
          :message="
            s__(
              'WorkItemDuoQuestion|%{strongStart}GitLab Duo%{strongEnd} changed the description to reflect this decision',
            )
          "
        >
          <template #strong="{ content }">
            <strong>{{ content }}</strong>
          </template>
        </gl-sprintf>
      </span>
      <gl-button
        :aria-controls="diffId"
        :aria-expanded="String(isExpanded)"
        :icon="isExpanded ? 'chevron-up' : 'chevron-down'"
        variant="link"
        class="!gl-text-sm"
        data-testid="duo-question-description-diff-toggle"
        @click="isExpanded = !isExpanded"
        >{{ toggleLabel }}</gl-button
      >
    </div>
    <gl-collapse :id="diffId" :visible="isExpanded">
      <gl-skeleton-loader v-if="isLoading" :lines="2" class="gl-mt-3" />
      <pre
        v-else-if="changedDiff"
        v-safe-html="changedDiff"
        class="gl-mb-0 gl-mt-3 gl-whitespace-pre-wrap"
        data-testid="duo-question-description-diff"
      ></pre>
      <p v-else class="gl-mb-0 gl-mt-3 gl-text-sm gl-text-subtle">
        {{ s__('WorkItemDuoQuestion|The description changes are no longer available.') }}
      </p>
    </gl-collapse>
  </div>
</template>
