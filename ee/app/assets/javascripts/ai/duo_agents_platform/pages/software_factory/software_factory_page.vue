<script>
import {
  GlAlert,
  GlBadge,
  GlButton,
  GlIcon,
  GlLoadingIcon,
  GlSprintf,
  GlTooltipDirective,
} from '@gitlab/ui';
import { debounce, uniqBy } from 'lodash-es';
import { s__, sprintf } from '~/locale';
import { parseErrorMessage } from '~/lib/utils/error_message';
import { updateProject } from '~/api/projects_api';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { visitUrl } from '~/lib/utils/url_utility';
import { projectNewMergeRequestPath } from '~/lib/utils/path_helpers/merge_requests';
import { projectEditBlobPath } from '~/lib/utils/path_helpers/repository';
import { workItemsGroupSettingsWorkItemsPath } from 'ee/lib/utils/path_helpers/group';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import lifecycleUpdateMutation from 'ee/groups/settings/work_items/custom_status/graphql/lifecycle_update.mutation.graphql';
import getDapFactoryConfigurationQuery from '../../graphql/queries/get_dap_factory_configuration.query.graphql';
import getDapFactoryFlowsQuery from '../../graphql/queries/get_dap_factory_flows.query.graphql';
import getDapFactoryStatusesQuery from '../../graphql/queries/get_dap_factory_statuses.query.graphql';
import validateDapFactoryConfigurationQuery from '../../graphql/queries/validate_dap_factory_configuration.query.graphql';
import commitDapFactoryConfigurationMutation from '../../graphql/mutations/commit_dap_factory_configuration.mutation.graphql';
import AutoReviewNotice from './components/auto_review_notice.vue';
import CommitModal from './components/commit_modal.vue';
import CreateStatusModal from './components/create_status_modal.vue';
import StageCard from './components/stage_card.vue';
import StageDrawer from './components/stage_drawer.vue';
import {
  ISSUE_WORK_ITEM_TYPE_NAME,
  SOFTWARE_FACTORY_TITLE,
  STAGE_LABELS,
  STAGE_REVIEW,
  STAGE_STATUS_CATEGORIES,
  VALIDATION_DEBOUNCE_MS,
} from './constants';
import {
  buildTemplate,
  disableStage,
  enableStage,
  findNextEnabledStage,
  findUnusedStatus,
  parseFactoryConfiguration,
  runsFlow,
  updateStage,
} from './factory_configuration_yaml';
import {
  isUnderPath,
  messagesUnder,
  stageMessagePath,
  statusMessagePath,
} from './validation_messages';

// Files::MultiService rejects a commit whose `lastCommitId` is behind. commitCreate returns no
// error code, so this matches its message, which is untranslated. Translating it breaks this.
const STALE_COMMIT_PATTERN = /changed since you started editing/i;

export default {
  name: 'SoftwareFactoryPage',
  components: {
    AutoReviewNotice,
    CommitModal,
    CreateStatusModal,
    GlAlert,
    GlBadge,
    GlButton,
    GlIcon,
    GlLoadingIcon,
    GlSprintf,
    PageHeading,
    StageCard,
    StageDrawer,
  },
  directives: {
    GlTooltip: GlTooltipDirective,
  },
  inject: ['projectPath', 'projectId'],
  apollo: {
    project: {
      query: getDapFactoryConfigurationQuery,
      variables() {
        return { fullPath: this.projectPath };
      },
      update(data) {
        return data.project ?? null;
      },
      result({ data, error }) {
        this.configurationLoaded = true;
        // A failed refetch hands back the cached data, which can predate the last commit.
        if (error) return;

        const configuration = data?.project?.dapFactoryConfiguration;
        if (!configuration) return;

        const loaded = configuration.exists
          ? (configuration.content ?? '')
          : buildTemplate(this.projectPath);
        const isPristine = this.content === null || this.content === this.loadedContent;

        this.loadedContent = loaded;
        if (!isPristine) return;

        this.content = loaded;
        this.baseCommitId = configuration.lastCommitId;
        this.validatedContent = parseFactoryConfiguration(loaded).error ? null : loaded;
      },
      // A failed refetch keeps the editor, so unsaved edits are not lost.
      error() {
        this.configurationLoaded = true;
        if (this.content === null) this.loadError = true;
      },
    },
    validation: {
      query: validateDapFactoryConfigurationQuery,
      fetchPolicy: 'no-cache',
      variables() {
        return { fullPath: this.projectPath, content: this.validatedContent };
      },
      skip() {
        return !this.validatedContent;
      },
      update(data) {
        return data.project?.dapFactoryConfigurationValidation ?? null;
      },
      // `result` also runs after a failure unless the error policy is `none`, so both hooks
      // record it rather than letting the previous answer stand.
      result({ data }) {
        this.validationFailed = !data?.project?.dapFactoryConfigurationValidation;
      },
      error() {
        this.validation = null;
        this.validationFailed = true;
      },
    },
    statusGroup: {
      query: getDapFactoryStatusesQuery,
      variables() {
        return { fullPath: this.rootNamespacePath };
      },
      update(data) {
        return data.group ?? null;
      },
      // A failed refetch keeps the statuses already on screen.
      error() {
        if (!this.statusGroup) this.statusesError = true;
      },
    },
    flows: {
      query: getDapFactoryFlowsQuery,
      variables() {
        return { fullPath: this.projectPath };
      },
      result({ data }) {
        if (data) this.flowsLoaded = true;
      },
      update(data) {
        return (data.project?.aiCatalogItems?.nodes ?? []).map(
          ({ id, name, foundationalFlowReference }) => ({
            id: getIdFromGraphQLId(id),
            name,
            foundationalFlowReference: foundationalFlowReference ?? null,
          }),
        );
      },
      error() {
        this.flowsError = true;
      },
    },
  },
  data() {
    return {
      project: null,
      validation: null,
      statusGroup: null,
      flows: [],
      flowsLoaded: false,
      flowsError: false,
      statusesError: false,
      reloadError: false,
      fileCommitted: false,
      content: null,
      loadedContent: null,
      baseCommitId: null,
      validatedContent: null,
      validationFailed: false,
      configurationLoaded: false,
      loadError: false,
      selectedStageName: null,
      commitModalVisible: false,
      commitOpensMergeRequest: false,
      isSaving: false,
      saveError: '',
      isStale: false,
      committed: false,
      createStatusVisible: false,
      createStatusName: '',
      createStatusStageName: null,
      createStatusSaving: false,
      createStatusError: '',
      savingSetting: '',
      autoReviewError: '',
    };
  },
  computed: {
    configuration() {
      return this.project?.dapFactoryConfiguration ?? null;
    },
    isLoading() {
      return !this.configurationLoaded;
    },
    isUnavailable() {
      return !this.isLoading && !this.loadError && !this.configuration;
    },
    defaultBranch() {
      return this.configuration?.defaultBranch ?? '';
    },
    // A refetch can fail after the file is created, so the commit itself also counts.
    isNewFile() {
      return Boolean(this.configuration) && !this.configuration.exists && !this.fileCommitted;
    },
    // The API withholds an oversized file's content rather than truncate it. Reading the blank as
    // an empty factory would let a save replace the whole file.
    isWithheld() {
      return Boolean(this.configuration?.exists) && this.configuration.content === null;
    },
    parsed() {
      return parseFactoryConfiguration(this.content ?? '');
    },
    isReadOnly() {
      return this.isWithheld || Boolean(this.parsed.error);
    },
    isDirty() {
      return this.content !== this.loadedContent;
    },
    canSave() {
      return (
        !this.isReadOnly &&
        (this.isDirty || this.isNewFile) &&
        Boolean(this.defaultBranch) &&
        !this.isSaving
      );
    },
    isValidationCurrent() {
      return (
        this.validation !== null &&
        this.validatedContent === this.content &&
        !this.$apollo.queries.validation.loading
      );
    },
    canCommitToDefaultBranch() {
      return this.canSave && this.isValidationCurrent && this.errors.length === 0;
    },
    commitBlockedReason() {
      if (!this.canSave) return '';

      if (this.validationFailed) {
        return s__(
          'DapSoftwareFactory|The configuration could not be checked. You can still open a merge request.',
        );
      }

      if (!this.isValidationCurrent) return s__('DapSoftwareFactory|Checking the configuration…');
      if (!this.errors.length) return '';

      return sprintf(
        s__(
          'DapSoftwareFactory|Fix the errors before committing to %{branch}. You can still open a merge request.',
        ),
        { branch: this.defaultBranch },
        false,
      );
    },
    editFilePath() {
      return projectEditBlobPath(
        this.projectPath,
        `${this.defaultBranch}/${this.configuration?.path}`,
      );
    },
    rootNamespacePath() {
      return this.projectPath.split('/')[0];
    },
    // Both settings are written through the project settings REST API, which needs the same
    // permission as the settings page. The configuration says what is allowed, not who may change it.
    autoReview() {
      const autoReview = this.configuration?.autoReview;
      if (!autoReview) return null;

      return {
        ...autoReview,
        canUpdate: Boolean(this.project?.userPermissions?.adminProject),
      };
    },
    isReviewStageEnabled() {
      return this.parsed.stages.some(({ name, enabled }) => name === STAGE_REVIEW && enabled);
    },
    reviewCardWarning() {
      if (!this.autoReview || this.autoReview.enabled) return '';

      return s__('DapSoftwareFactory|Will not start: automatic reviews are off');
    },
    canCreateStatus() {
      return Boolean(this.statusGroup?.userPermissions?.adminWorkItemLifecycle);
    },
    statusSettingsPath() {
      return this.statusGroup ? workItemsGroupSettingsWorkItemsPath(this.statusGroup.fullPath) : '';
    },
    statusLifecycles() {
      return this.statusGroup?.lifecycles?.nodes ?? [];
    },
    statusNames() {
      return uniqBy(
        this.statusLifecycles.flatMap(({ statuses }) => statuses ?? []),
        ({ name }) => name.toLowerCase(),
      ).map(({ name }) => name);
    },
    defaultStatusLifecycleId() {
      const issueLifecycle = this.statusLifecycles.find(({ workItemTypes }) =>
        workItemTypes?.some(({ name }) => name === ISSUE_WORK_ITEM_TYPE_NAME),
      );

      return (issueLifecycle ?? this.statusLifecycles[0])?.id ?? null;
    },
    usesDefaultStatuses() {
      return this.statusLifecycles.some(({ id }) => id.includes('SystemDefined'));
    },
    errors() {
      if (this.validation) return this.validation.errors ?? [];

      return this.isDirty ? [] : (this.configuration?.errors ?? []);
    },
    warnings() {
      if (this.validation) return this.validation.warnings ?? [];

      return this.isDirty ? [] : (this.configuration?.warnings ?? []);
    },
    // Stage errors show on their card and in the drawer. Warnings never reach a card.
    messageGroups() {
      const generalErrors = this.errors.filter(
        ({ path }) => !this.parsed.stages.some(({ name }) => this.isStagePath(path, name)),
      );

      return [
        {
          testId: 'general-errors',
          variant: 'danger',
          title: s__('DapSoftwareFactory|The configuration has errors'),
          messages: generalErrors,
        },
        { testId: 'warnings', variant: 'warning', title: '', messages: this.warnings },
      ].filter(({ messages }) => messages.length);
    },
    selectedStage() {
      return this.parsed.stages.find(({ name }) => name === this.selectedStageName) ?? null;
    },
    nextStage() {
      return this.selectedStage
        ? findNextEnabledStage(this.parsed.stages, this.selectedStage.name)
        : null;
    },
    usedStatuses() {
      if (!this.selectedStage) return {};

      const selectedRunsFlow = runsFlow(this.selectedStage);

      return Object.fromEntries(
        this.parsed.stages
          .filter(
            (stage) =>
              stage.name !== this.selectedStage.name &&
              stage.enabled &&
              stage.status &&
              (selectedRunsFlow || runsFlow(stage)),
          )
          .map(({ name, status }) => [status.toLowerCase(), STAGE_LABELS[name]]),
      );
    },
    // Vue escapes this on render, so sprintf must not escape it first.
    commitButtonText() {
      return sprintf(
        s__('DapSoftwareFactory|Commit to %{branch}'),
        { branch: this.defaultBranch },
        false,
      );
    },
  },
  watch: {
    content(content, previous) {
      if (previous !== null) this.debouncedValidate(content);
    },
  },
  created() {
    this.debouncedValidate = debounce((content) => {
      this.validatedContent = content;
    }, VALIDATION_DEBOUNCE_MS);
  },
  beforeUnmount() {
    this.debouncedValidate.cancel();
  },
  methods: {
    // The `review` block is not part of the Review stage: the drawer has no field for it, so its
    // errors would block a commit while showing nowhere.
    isStagePath(path, stageName) {
      return (
        isUnderPath(path, stageMessagePath(stageName)) ||
        isUnderPath(path, statusMessagePath(stageName))
      );
    },
    stageMessages(messages, stageName) {
      if (!stageName) return [];

      return [
        ...messagesUnder(messages, statusMessagePath(stageName)),
        ...messagesUnder(messages, stageMessagePath(stageName)),
      ];
    },
    stageErrorCount(stageName) {
      return this.errors.filter(({ path }) => this.isStagePath(path, stageName)).length;
    },
    // Until the catalog arrives a real flow cannot be told from a missing one, so say nothing.
    flowName(flow) {
      if (flow === null || flow === undefined || !this.flowsLoaded) return '';

      return (
        this.flows.find(
          ({ id, foundationalFlowReference }) =>
            String(id) === String(flow) || foundationalFlowReference === flow,
        )?.name ?? sprintf(s__('DapSoftwareFactory|Unknown flow (%{flow})'), { flow }, false)
      );
    },
    onUpdateStage(changes) {
      this.content = updateStage(this.content, this.selectedStageName, changes);
    },
    onToggleEnabled({ enabled, settings = {} }) {
      const stageName = this.selectedStageName;

      if (!enabled) {
        this.content = disableStage(this.content, stageName);
        return;
      }

      const kept = this.selectedStage?.status;
      const candidates = kept ? [kept, ...this.statusNames] : this.statusNames;

      this.content = enableStage(this.content, stageName, {
        ...settings,
        status: findUnusedStatus(this.parsed.stages, candidates, stageName),
      });
    },
    enableAutoReview() {
      return this.updateReviewSetting(
        'auto-review',
        { auto_duo_code_review_enabled: true },
        s__(
          'DapSoftwareFactory|Automatic reviews could not be turned on. Change the setting in the project settings instead.',
        ),
      );
    },
    enableDecisions() {
      return this.updateReviewSetting(
        'decisions',
        { duo_code_review_decisions_enabled: true },
        s__(
          'DapSoftwareFactory|Approvals and change requests could not be turned on. Change the setting in the project settings instead.',
        ),
      );
    },
    async updateReviewSetting(setting, attributes, failureMessage) {
      if (this.savingSetting) return;

      this.savingSetting = setting;
      this.autoReviewError = '';

      try {
        await updateProject(this.projectId, attributes);
        // The endpoint silently drops a setting the project may not have, so the refetched
        // configuration, not an optimistic update, decides whether the notice goes away.
        await this.refetchConfiguration();
      } catch {
        this.autoReviewError = failureMessage;
      } finally {
        this.savingSetting = '';
      }
    },
    onCreateStatus(name) {
      this.createStatusStageName = this.selectedStageName;
      this.createStatusName = name;
      this.createStatusError = '';
      this.createStatusVisible = true;
    },
    async onCreateStatusSubmit({ name, category, color, lifecycleId }) {
      const lifecycle = this.statusLifecycles.find(({ id }) => id === lifecycleId);
      if (!lifecycle) return;

      const statuses = [
        ...lifecycle.statuses.map((status) => ({
          id: status.id,
          name: status.name,
          color: status.color,
          description: status.description ?? '',
          // The status reads back lowercase, but the input only accepts the enum name.
          category: status.category?.toUpperCase(),
        })),
        { name, color, category, description: '' },
      ];
      // The defaults are sent as positions in the new array, so each is found again by ID.
      const indexOf = (status) =>
        Math.max(
          0,
          statuses.findIndex(({ id }) => id && id === status?.id),
        );

      this.createStatusSaving = true;
      this.createStatusError = '';

      try {
        const { data } = await this.$apollo.mutate({
          mutation: lifecycleUpdateMutation,
          variables: {
            input: {
              namespacePath: this.statusGroup.fullPath,
              id: lifecycle.id,
              statuses,
              defaultOpenStatusIndex: indexOf(lifecycle.defaultOpenStatus),
              defaultClosedStatusIndex: indexOf(lifecycle.defaultClosedStatus),
              defaultDuplicateStatusIndex: indexOf(lifecycle.defaultDuplicateStatus),
            },
          },
        });
        const errors = data?.lifecycleUpdate?.errors ?? [];

        if (errors.length) {
          this.createStatusError = errors.join(' ');
          return;
        }
      } catch (error) {
        this.createStatusError = parseErrorMessage(
          error,
          s__('DapSoftwareFactory|The status could not be created.'),
        );
        return;
      } finally {
        this.createStatusSaving = false;
      }

      // Close before the refetch: once the new status arrives, the name still in the form would
      // be flagged as a duplicate and read as a failed create.
      this.createStatusVisible = false;

      try {
        await this.$apollo.queries.statusGroup.refetch();
      } catch {
        // The status exists either way. The validator checks it against the group on save.
      }

      this.content = updateStage(this.content, this.createStatusStageName, { status: name });
    },
    openCommitModal(openMergeRequest) {
      this.commitOpensMergeRequest = openMergeRequest;
      this.commitModalVisible = true;
    },
    // Never throws: a failed refetch only means the page keeps what it has, so it must not be
    // reported as a failed commit or settings write.
    async refetchConfiguration() {
      try {
        await this.$apollo.queries.project.refetch();
        return true;
      } catch {
        return false;
      }
    },
    resetToLoaded() {
      this.content = this.loadedContent;
      this.baseCommitId = this.configuration?.lastCommitId ?? null;
    },
    async reload() {
      this.saveError = '';
      this.reloadError = false;

      if (!(await this.refetchConfiguration())) {
        this.reloadError = true;
        return;
      }

      this.isStale = false;
      this.resetToLoaded();
    },
    async onCommitSubmit({ message, branch }) {
      if (this.isSaving || !this.canSave) return;

      const openMergeRequest = this.commitOpensMergeRequest;
      if (!openMergeRequest && !this.canCommitToDefaultBranch) return;

      const targetBranch = openMergeRequest ? branch : this.defaultBranch;
      const { content } = this;

      this.commitModalVisible = false;
      this.isSaving = true;
      this.saveError = '';
      this.isStale = false;
      this.committed = false;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: commitDapFactoryConfigurationMutation,
          variables: {
            action: this.isNewFile ? 'CREATE' : 'UPDATE',
            projectPath: this.projectPath,
            branch: targetBranch,
            startBranch: this.defaultBranch,
            message,
            filePath: this.configuration.path,
            // The commit the edits started from, not the latest one a refetch has seen.
            lastCommitId: this.baseCommitId,
            content,
          },
        });
        const errors = data?.commitCreate?.errors ?? [];

        if (errors.length) {
          this.handleCommitErrors(errors);
          return;
        }

        if (openMergeRequest) {
          visitUrl(
            projectNewMergeRequestPath(this.projectPath, {
              merge_request: { source_branch: targetBranch, target_branch: this.defaultBranch },
            }),
          );
          return;
        }

        // The refetch may fail, or skip the commit ID because the author kept editing, so take it
        // from the commit itself.
        this.baseCommitId = data.commitCreate.commit?.sha ?? this.baseCommitId;
        this.fileCommitted = true;
        this.loadedContent = content;
        this.committed = true;
        await this.refetchConfiguration();
      } catch (error) {
        this.handleCommitErrors([
          parseErrorMessage(error, s__('DapSoftwareFactory|Your changes could not be committed.')),
        ]);
      } finally {
        this.isSaving = false;
      }
    },
    handleCommitErrors(errors) {
      this.reloadError = false;
      this.isStale = errors.some((error) => STALE_COMMIT_PATTERN.test(error));
      this.saveError = this.isStale ? '' : errors.join(' ');
    },
  },
  SOFTWARE_FACTORY_TITLE,
  STAGE_REVIEW,
  STAGE_STATUS_CATEGORIES,
};
</script>

<template>
  <div>
    <page-heading>
      <template #heading>
        <span class="gl-flex gl-items-center gl-gap-3">
          {{ $options.SOFTWARE_FACTORY_TITLE }}
          <gl-badge variant="neutral">{{ __('Beta') }}</gl-badge>
        </span>
      </template>
      <template #description>
        {{
          s__(
            'DapSoftwareFactory|Configure how work items move through each stage. Changes are saved to the configuration file in the repository.',
          )
        }}
      </template>
      <template v-if="content !== null && !isReadOnly" #actions>
        <gl-button
          category="tertiary"
          :disabled="!isDirty || isSaving"
          data-testid="discard-button"
          @click="resetToLoaded"
        >
          {{ s__('DapSoftwareFactory|Discard changes') }}
        </gl-button>
        <gl-button
          :disabled="!canSave"
          :loading="isSaving && commitOpensMergeRequest"
          data-testid="open-merge-request-button"
          @click="openCommitModal(true)"
        >
          {{ s__('DapSoftwareFactory|Open merge request') }}
        </gl-button>
        <span
          v-gl-tooltip
          :title="commitBlockedReason"
          :tabindex="commitBlockedReason ? 0 : null"
          data-testid="commit-button-wrapper"
        >
          <gl-button
            variant="confirm"
            :disabled="!canCommitToDefaultBranch"
            :loading="isSaving && !commitOpensMergeRequest"
            data-testid="commit-button"
            @click="openCommitModal(false)"
          >
            {{ commitButtonText }}
          </gl-button>
        </span>
      </template>
    </page-heading>

    <gl-loading-icon v-if="isLoading" size="lg" class="gl-mt-7" />

    <gl-alert v-else-if="loadError" variant="danger" :dismissible="false" data-testid="load-error">
      {{
        s__(
          'DapSoftwareFactory|The configuration could not be loaded. Refresh the page to try again.',
        )
      }}
    </gl-alert>

    <gl-alert
      v-else-if="isUnavailable"
      variant="warning"
      :dismissible="false"
      data-testid="unavailable"
    >
      {{ s__('DapSoftwareFactory|The software factory is not available for this project.') }}
    </gl-alert>

    <template v-else-if="content !== null">
      <div class="gl-mb-5 gl-flex gl-flex-col gl-gap-3">
        <gl-alert
          v-if="isStale"
          variant="danger"
          :title="s__('DapSoftwareFactory|The configuration file has changed')"
          :primary-button-text="__('Reload')"
          :dismissible="false"
          data-testid="stale-alert"
          @primary-action="reload"
        >
          {{
            sprintf(
              s__(
                'DapSoftwareFactory|Someone changed the file on %{branch} since you loaded it. Reload to get the latest version, then make your changes again.',
              ),
              { branch: defaultBranch },
              false,
            )
          }}
          <p v-if="reloadError" class="gl-mb-0 gl-mt-2" data-testid="reload-error">
            {{ s__('DapSoftwareFactory|The configuration could not be reloaded. Try again.') }}
          </p>
        </gl-alert>

        <gl-alert
          v-if="saveError"
          variant="danger"
          :title="s__('DapSoftwareFactory|Your changes could not be committed')"
          data-testid="save-error"
          @dismiss="saveError = ''"
        >
          {{ saveError }}
        </gl-alert>

        <gl-alert
          v-if="committed"
          variant="success"
          data-testid="commit-success"
          @dismiss="committed = false"
        >
          {{
            sprintf(
              s__(
                'DapSoftwareFactory|Changes committed. Sync runs after the commit lands on %{branch}.',
              ),
              { branch: defaultBranch },
              false,
            )
          }}
        </gl-alert>

        <gl-alert
          v-if="isNewFile && !isReadOnly"
          variant="info"
          :dismissible="false"
          data-testid="new-file-alert"
        >
          <gl-sprintf
            :message="
              s__(
                'DapSoftwareFactory|This project has no %{path} file yet. Saving creates it on %{branch}.',
              )
            "
          >
            <template #path>
              <code>{{ configuration.path }}</code>
            </template>
            <template #branch>{{ defaultBranch }}</template>
          </gl-sprintf>
        </gl-alert>

        <gl-alert
          v-if="autoReviewError"
          variant="danger"
          data-testid="auto-review-error"
          @dismiss="autoReviewError = ''"
        >
          {{ autoReviewError }}
        </gl-alert>

        <gl-alert
          v-if="flowsError"
          variant="warning"
          :dismissible="false"
          data-testid="flows-error"
        >
          {{
            s__(
              'DapSoftwareFactory|The flows could not be loaded, so flows cannot be named or picked. Refresh the page to try again.',
            )
          }}
        </gl-alert>

        <gl-alert
          v-if="statusesError"
          variant="warning"
          :dismissible="false"
          data-testid="statuses-error"
        >
          {{
            s__(
              'DapSoftwareFactory|The statuses could not be loaded, so they cannot be picked or created. Refresh the page to try again.',
            )
          }}
        </gl-alert>

        <auto-review-notice
          v-if="autoReview && isReviewStageEnabled && !isReadOnly"
          :auto-review="autoReview"
          :saving="savingSetting"
          @enable-auto-review="enableAutoReview"
          @enable-decisions="enableDecisions"
        />
      </div>

      <gl-alert
        v-if="isWithheld"
        variant="danger"
        :title="s__('DapSoftwareFactory|The configuration file is too large to edit here')"
        :primary-button-text="s__('DapSoftwareFactory|Edit file in repository')"
        :primary-button-link="editFilePath"
        :dismissible="false"
        class="gl-mb-5"
        data-testid="too-large-error"
      >
        {{
          s__(
            'DapSoftwareFactory|The file is not shown, so that saving here cannot replace it. Edit it in the repository instead.',
          )
        }}
      </gl-alert>

      <template v-else-if="parsed.error">
        <gl-alert
          variant="danger"
          :title="s__('DapSoftwareFactory|The configuration file could not be read')"
          :primary-button-text="s__('DapSoftwareFactory|Edit file in repository')"
          :primary-button-link="editFilePath"
          :dismissible="false"
          class="gl-mb-5"
          data-testid="parse-error"
        >
          <p class="gl-mb-2">
            {{
              s__(
                'DapSoftwareFactory|Fix the file in the repository to edit it here. The error was:',
              )
            }}
          </p>
          <pre class="gl-mb-0 gl-whitespace-pre-wrap">{{ parsed.error }}</pre>
        </gl-alert>
        <pre
          class="gl-border gl-rounded-base gl-bg-subtle gl-p-4"
          data-testid="read-only-content"
          >{{ content }}</pre>
      </template>

      <template v-else>
        <gl-alert
          v-for="group in messageGroups"
          :key="group.testId"
          :variant="group.variant"
          :title="group.title"
          :dismissible="false"
          class="gl-mb-5"
          :data-testid="group.testId"
        >
          <ul class="gl-mb-0 gl-pl-5">
            <li v-for="(message, index) in group.messages" :key="index">
              <code v-if="message.path">{{ message.path }}</code> {{ message.message }}
            </li>
          </ul>
        </gl-alert>

        <div class="gl-border gl-overflow-x-auto gl-rounded-lg gl-bg-subtle gl-p-6">
          <ol class="gl-m-0 gl-flex gl-min-w-max gl-list-none gl-items-start gl-p-0">
            <li
              v-for="(stage, index) in parsed.stages"
              :key="stage.name"
              class="gl-flex gl-items-start"
            >
              <stage-card
                :stage="stage"
                :position="index + 1"
                :flow-name="flowName(stage.flow)"
                :error-count="stageErrorCount(stage.name)"
                :selected="stage.name === selectedStageName"
                :warning="stage.name === $options.STAGE_REVIEW ? reviewCardWarning : ''"
                @select="selectedStageName = $event"
              />
              <span
                v-if="index < parsed.stages.length - 1"
                class="gl-flex gl-w-9 gl-shrink-0 gl-items-center gl-justify-center gl-self-center gl-text-subtle"
              >
                <gl-icon name="chevron-lg-right" />
              </span>
            </li>
          </ol>
        </div>

        <stage-drawer
          :open="Boolean(selectedStage)"
          :stage="selectedStage"
          :next-stage="nextStage"
          :status-names="statusNames"
          :statuses-loading="$apollo.queries.statusGroup.loading"
          :used-statuses="usedStatuses"
          :can-create-status="canCreateStatus"
          :status-settings-path="statusSettingsPath"
          :flows="flows"
          :flows-loading="!flowsLoaded"
          :errors="stageMessages(errors, selectedStageName)"
          :warnings="stageMessages(warnings, selectedStageName)"
          @close="selectedStageName = null"
          @update-stage="onUpdateStage"
          @toggle-enabled="onToggleEnabled"
          @create-status="onCreateStatus"
        />

        <create-status-modal
          v-if="statusGroup && canCreateStatus"
          :visible="createStatusVisible"
          :group-name="statusGroup.name"
          :initial-name="createStatusName"
          :initial-category="$options.STAGE_STATUS_CATEGORIES[createStatusStageName]"
          :lifecycles="statusLifecycles"
          :initial-lifecycle-id="defaultStatusLifecycleId"
          :existing-names="statusNames"
          :uses-default-statuses="usesDefaultStatuses"
          :is-saving="createStatusSaving"
          :error="createStatusError"
          @submit="onCreateStatusSubmit"
          @hide="createStatusVisible = false"
        />
      </template>

      <commit-modal
        v-if="defaultBranch"
        :visible="commitModalVisible"
        :open-merge-request="commitOpensMergeRequest"
        :default-branch="defaultBranch"
        :error-count="errors.length"
        @submit="onCommitSubmit"
        @hide="commitModalVisible = false"
      />
    </template>
  </div>
</template>
