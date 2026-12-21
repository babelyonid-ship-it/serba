<script>
import {
  GlAlert,
  GlButton,
  GlFormCharacterCount,
  GlFormTextarea,
  GlIcon,
  GlLoadingIcon,
  GlSprintf,
} from '@gitlab/ui';
import { createAlert } from '~/alert';
import { fetchPolicies } from '~/lib/graphql';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import getAiUserMemory from '../graphql/queries/user_memory.query.graphql';
import aiUserMemoryUpdate from '../graphql/mutations/update_user_memory.mutation.graphql';
import { USER_MEMORY_DISABLED_ERROR } from '../constants';
import MemoryEmptyState from './memory_empty_state.vue';

export const AUTOSAVE_DELAY_MS = 1000;

export default {
  name: 'MemoryEditor',
  components: {
    GlAlert,
    GlButton,
    GlFormCharacterCount,
    GlFormTextarea,
    GlIcon,
    GlLoadingIcon,
    GlSprintf,
    MemoryEmptyState,
    TimeAgoTooltip,
  },
  props: {
    scope: { type: Object, required: true },
    groupName: { type: String, required: false, default: '' },
    maxLength: { type: Number, required: true },
  },
  emits: ['save-error', 'save'],
  data() {
    return {
      memory: null,
      draft: '',
      loadFailed: false,
      isAdding: false,
      pendingSaves: 0,
      justSaved: false,
      undoContent: null,
      conflict: null,
    };
  },
  apollo: {
    memory: {
      query: getAiUserMemory,
      // GitLab Duo also writes memory, so skip the cache.
      fetchPolicy: fetchPolicies.NETWORK_ONLY,
      variables() {
        return this.scope;
      },
      update: (data) => data.currentUser?.aiUserMemory ?? null,
      result() {
        this.draft = this.savedContent;
      },
      error(error) {
        this.loadFailed = true;
        createAlert({
          message: s__('DuoUserMemory|Could not load your memory. Refresh the page.'),
          error,
          captureError: true,
        });
      },
    },
  },
  computed: {
    isSaving() {
      return this.pendingSaves > 0;
    },
    heading() {
      if (!this.groupName) return s__('DuoUserMemory|What GitLab Duo remembers');
      const text = s__('DuoUserMemory|What GitLab Duo remembers in %{group}');
      return sprintf(text, { group: this.groupName }, false);
    },
    savedContent() {
      return this.memory?.content ?? '';
    },
    savedAt() {
      return this.memory?.updatedAt;
    },
    isDirty() {
      // save() stores a blank draft as empty, so a blank draft matches empty saved memory.
      const draft = this.draft.trim() ? this.draft : '';
      return draft !== this.savedContent;
    },
    draftLength() {
      return [...this.draft].length;
    },
    // The backend counts code points, but GlFormCharacterCount counts UTF-16 code units,
    // so an emoji counts as 2. Raise the limit by the difference to count code points.
    countLimit() {
      return this.maxLength + this.draft.length - this.draftLength;
    },
    isOverLimit() {
      return this.draftLength > this.maxLength;
    },
    overLimitText() {
      const count = this.draftLength - this.maxLength;
      const text = n__(
        'DuoUserMemory|Not saved. Remove %{count} character to save your changes.',
        'DuoUserMemory|Not saved. Remove %{count} characters to save your changes.',
        count,
      );
      return sprintf(text, { count: formatNumber(count) });
    },
    showEmptyState() {
      return (
        !this.savedContent && !this.draft && !this.isAdding && !this.justSaved && !this.conflict
      );
    },
  },
  watch: {
    draft() {
      this.queueSave();
    },
  },
  created() {
    // Saves run one at a time, so each one sends the version the previous one returned.
    this.saveQueue = Promise.resolve();
  },
  mounted() {
    window.addEventListener('beforeunload', this.onBeforeUnload);
    document.addEventListener('visibilitychange', this.onVisibilityChange);
  },
  beforeUnmount() {
    window.removeEventListener('beforeunload', this.onBeforeUnload);
    document.removeEventListener('visibilitychange', this.onVisibilityChange);
    this.flushSave();
  },
  methods: {
    onBeforeUnload(event) {
      if (!this.isDirty && !this.isSaving) return;
      this.flushSave();
      event.preventDefault();
    },
    async onVisibilityChange() {
      if (document.visibilityState !== 'visible' || !this.canRefresh()) return;

      const loadedVersion = this.memory?.version ?? null;
      try {
        const { data } = await this.$apollo.query({
          query: getAiUserMemory,
          variables: this.scope,
          // Writing to the cache would make the `memory` query refetch.
          fetchPolicy: fetchPolicies.NO_CACHE,
        });
        const latest = data.currentUser?.aiUserMemory ?? null;
        if (!this.canRefresh() || (this.memory?.version ?? null) !== loadedVersion) return;
        if ((latest?.version ?? null) === loadedVersion) return;

        this.memory = latest;
        this.draft = this.savedContent;
        this.justSaved = false;
        this.undoContent = null;
      } catch (error) {
        // No alert: the version check on save still prevents overwriting newer memory.
        Sentry.captureException(error);
      }
    },
    canRefresh() {
      return !this.loadFailed && !this.isDirty && !this.isSaving && !this.conflict;
    },
    cancelSave() {
      clearTimeout(this.saveTimer);
      this.saveTimer = null;
    },
    queueSave() {
      this.cancelSave();
      if (this.isDirty && !this.isOverLimit && !this.conflict) {
        this.saveTimer = setTimeout(this.flushSave, AUTOSAVE_DELAY_MS);
      }
    },
    flushSave() {
      if (!this.saveTimer) return;
      this.cancelSave();
      this.save(this.draft);
    },
    async onUndo() {
      const content = this.undoContent;
      this.draft = content;
      // The Undo button goes away, so keep focus in the editor.
      this.$refs.textarea.focus();
      // Let the draft watcher run first, so it does not queue a second save.
      await this.$nextTick();
      this.cancelSave();
      await this.save(content, { offerUndo: false });
    },
    save(content, options) {
      this.pendingSaves += 1;
      const result = this.saveQueue.then(() => this.performSave(content, options));
      this.saveQueue = result.finally(() => {
        this.pendingSaves -= 1;
      });
      return result;
    },
    async performSave(content, { offerUndo = true } = {}) {
      if (this.conflict) return;
      if ((content.trim() ? content : '') === this.savedContent) return;

      const previousContent = this.savedContent;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: aiUserMemoryUpdate,
          variables: {
            ...this.scope,
            content: content.trim() ? content : null,
            version: this.memory?.version ?? null,
          },
        });
        const { userMemory, conflict, errors } = data.aiUserMemoryUpdate;

        if (conflict) {
          this.onConflict(userMemory);
          return;
        }
        if (errors.length) {
          this.onSaveError(errors[0]);
          return;
        }
        this.$emit('save');
        this.memory = userMemory;
        this.justSaved = true;
        this.undoContent = offerUndo ? previousContent : null;
        this.queueSave();
        this.saveErrorAlert?.dismiss();
      } catch (error) {
        this.onSaveError(s__('DuoUserMemory|Could not save your memory. Try again.'), error);
      }
    },
    onConflict(latest) {
      this.cancelSave();
      this.saveErrorAlert?.dismiss();
      this.justSaved = false;
      this.undoContent = null;
      this.conflict = { latest };
    },
    async onOverwrite() {
      if (this.isOverLimit) return;
      // Adopting the latest version makes the next save an explicit overwrite.
      this.memory = this.conflict.latest;
      this.conflict = null;
      // The conflict alert goes away, so keep focus in the editor.
      this.$refs.textarea.focus();
      await this.save(this.draft);
    },
    async onDiscard() {
      this.memory = this.conflict.latest;
      this.conflict = null;
      this.draft = this.savedContent;
      // The conflict alert goes away, and the editor too if the memory was deleted elsewhere.
      await this.$nextTick();
      if (this.showEmptyState) {
        this.$refs.emptyState.focusAddButton();
      } else {
        this.$refs.textarea.focus();
      }
    },
    onSaveError(message, error) {
      const reason = error?.graphQLErrors?.[0]?.message || message;
      this.$emit('save-error', reason);
      this.saveErrorAlert?.dismiss();
      // The Memory page shows its own notice when memory is off.
      if (reason.includes(USER_MEMORY_DISABLED_ERROR)) return;
      this.saveErrorAlert = createAlert({ message, error, captureError: true });
    },
    countText(count, overLimit) {
      const text = overLimit
        ? n__('%{count} character over limit', '%{count} characters over limit', count)
        : n__('%{count} character remaining', '%{count} characters remaining', count);
      return sprintf(text, { count: formatNumber(count) });
    },
  },
};
</script>

<template>
  <gl-loading-icon v-if="$apollo.queries.memory.loading" size="lg" class="gl-mt-5" />
  <div v-else-if="!loadFailed">
    <memory-empty-state
      v-if="showEmptyState"
      ref="emptyState"
      :group-name="groupName"
      @add="isAdding = true"
    />
    <template v-else>
      <h2 id="user-memory-heading" class="gl-heading-3 gl-mb-3" data-testid="memory-heading">
        {{ heading }}
      </h2>
      <gl-alert
        v-if="conflict"
        class="gl-mb-3"
        variant="warning"
        :dismissible="false"
        data-testid="conflict-alert"
      >
        {{
          s__(
            "DuoUserMemory|Your changes weren't saved because your memory changed while you were editing.",
          )
        }}
        <template #actions>
          <gl-button
            variant="confirm"
            :disabled="isOverLimit"
            data-testid="overwrite-button"
            @click="onOverwrite"
          >
            {{ s__('DuoUserMemory|Save and overwrite') }}
          </gl-button>
          <gl-button class="gl-ml-3" data-testid="discard-button" @click="onDiscard">
            {{ s__('DuoUserMemory|Discard changes') }}
          </gl-button>
        </template>
      </gl-alert>
      <gl-form-textarea
        ref="textarea"
        v-model="draft"
        rows="12"
        :no-resize="false"
        :autofocus="isAdding"
        :state="isOverLimit ? false : null"
        aria-labelledby="user-memory-heading"
        aria-describedby="user-memory-count"
      />
      <div class="gl-mt-2 gl-flex gl-items-center gl-gap-3 gl-text-sm gl-text-subtle">
        <div role="status" data-testid="save-status">
          <span v-if="isOverLimit" class="gl-text-danger" data-testid="over-limit-status">
            <gl-icon name="error" variant="danger" :size="12" />
            {{ overLimitText }}
          </span>
          <span v-else-if="!isDirty && justSaved" data-testid="saved-status">
            <gl-icon name="check" variant="success" :size="12" />
            {{ s__('DuoUserMemory|Saved just now') }}
            <template v-if="undoContent !== null">
              &middot;
              <gl-button
                variant="link"
                class="!gl-align-baseline !gl-text-sm"
                :disabled="isSaving"
                data-testid="undo-button"
                @click="onUndo"
              >
                {{ s__('DuoUserMemory|Undo') }}
              </gl-button>
            </template>
          </span>
          <span v-else-if="!isDirty && savedAt" data-testid="saved-status">
            <gl-sprintf :message="s__('DuoUserMemory|Saved %{timeAgo}')">
              <template #timeAgo>
                <time-ago-tooltip :time="savedAt" />
              </template>
            </gl-sprintf>
          </span>
        </div>
        <gl-form-character-count
          class="gl-ml-auto"
          :value="draft"
          :limit="countLimit"
          count-text-id="user-memory-count"
        >
          <template #remaining-count-text="{ count }">
            {{ countText(count, false) }}
          </template>
          <template #over-limit-text="{ count }">
            {{ countText(count, true) }}
          </template>
        </gl-form-character-count>
      </div>
    </template>
  </div>
</template>
