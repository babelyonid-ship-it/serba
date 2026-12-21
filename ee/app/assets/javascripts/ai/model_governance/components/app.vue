<script>
import { GlSkeletonLoader, GlToastMixin } from '@gitlab/ui';
import { createAlert } from '~/alert';
import { s__, sprintf } from '~/locale';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import getModelBoundaryQuery from '../graphql/get_model_boundary.query.graphql';
import updateModelBoundaryMutation from '../graphql/update_model_boundary.mutation.graphql';
import {
  DEFAULT_REASON,
  allowedCount,
  draftFromBoundary,
  evaluateModels,
  mutationInput,
  sameDraft,
  sortedModels,
} from '../utils';
import BoundarySummary from './boundary_summary.vue';
import FamiliesSettingsSection from './families_settings_section.vue';
import ModelsSettingsBlock from './models_settings_block.vue';
import ProvenanceSettingsSection from './provenance_settings_section.vue';
import ProvidersSettingsSection from './providers_settings_section.vue';
import SaveBar from './save_bar.vue';

const toggled = (list, value, include) =>
  include ? [...new Set([...list, value])] : list.filter((item) => item !== value);

export default {
  name: 'ModelGovernanceApp',
  components: {
    BoundarySummary,
    FamiliesSettingsSection,
    GlSkeletonLoader,
    ModelsSettingsBlock,
    PageHeading,
    ProvenanceSettingsSection,
    ProvidersSettingsSection,
    SaveBar,
  },
  mixins: [GlToastMixin],
  props: {
    fullPath: {
      type: String,
      required: true,
    },
  },
  data() {
    return {
      saved: null,
      draft: null,
      loadFailed: false,
      saving: false,
      submitted: null,
      saveAlert: null,
    };
  },
  apollo: {
    saved: {
      query: getModelBoundaryQuery,
      variables() {
        return { fullPath: this.fullPath };
      },
      update: (data) => data.aiModelBoundary,
      result({ data }) {
        if (!data) return;

        const boundary = data.aiModelBoundary;
        if (!boundary?.models?.nodes.length) {
          // eslint-disable-next-line @gitlab/require-i18n-strings -- Sentry message, not shown to users
          this.onLoadError(new Error('Model governance roster was empty'));
          return;
        }
        if (!this.draft) {
          this.draft = draftFromBoundary(boundary);
        }
      },
      error(error) {
        this.onLoadError(error);
      },
    },
  },
  computed: {
    intro() {
      return sprintf(
        s__(
          'ModelBoundary|Choose which models GitLab Duo can use in %{name}. Subgroups and projects inherit these settings and can only narrow them.',
        ),
        { name: this.fullPath },
        false,
      );
    },
    loading() {
      return !this.loadFailed && !this.draft;
    },
    models() {
      return sortedModels(this.saved.models.nodes);
    },
    // Until the catalog records a developer country, the server's fail-closed rule would block every model. A saved
    // exclusion keeps the section, so an exclusion set through the API can be lifted here.
    showProvenance() {
      return (
        this.saved.excludedDeveloperCountries.length > 0 ||
        this.models.some(({ developerCountry }) => developerCountry)
      );
    },
    dirty() {
      return !sameDraft(this.draft, draftFromBoundary(this.saved));
    },
    savedResults() {
      return Object.fromEntries(
        this.saved.models.nodes.map(({ baseModel, status, rule, setBy }) => [
          baseModel,
          { status, rule, setBy },
        ]),
      );
    },
    draftResults() {
      return evaluateModels(this.saved.models.nodes, [{ setBy: this.fullPath, ...this.draft }]);
    },
    afterAllowed() {
      return allowedCount(this.draftResults);
    },
    // The server stays the authority: the preview only stands in for it while there are unsaved changes.
    results() {
      return this.dirty ? this.draftResults : this.savedResults;
    },
  },
  methods: {
    onLoadError(error) {
      this.loadFailed = true;
      createAlert({
        message: s__(
          'ModelBoundary|Model governance settings could not be loaded. Refresh the page to try again.',
        ),
        captureError: true,
        error,
      });
    },
    updateList(key, value, include) {
      this.draft = { ...this.draft, [key]: toggled(this.draft[key], value, include) };
    },
    onProvenance(country, excluded) {
      this.updateList('excludedDeveloperCountries', country, excluded);
    },
    onProvider(provider, allowed) {
      this.updateList('blockedProviders', provider, !allowed);
    },
    onFamily(family, allowed) {
      this.updateList('blockedFamilies', family, !allowed);
    },
    onModel(baseModel, allowed) {
      const { [baseModel]: removed, ...rest } = this.draft.blockedModels;
      this.draft = {
        ...this.draft,
        blockedModels: allowed ? rest : { ...rest, [baseModel]: removed || DEFAULT_REASON },
      };
    },
    onReason(baseModel, reason) {
      this.draft = {
        ...this.draft,
        blockedModels: { ...this.draft.blockedModels, [baseModel]: reason },
      };
    },
    cancel() {
      this.draft = draftFromBoundary(this.saved);
    },
    onSaveError(error) {
      this.saveAlert = createAlert({
        message: s__('ModelBoundary|The changes could not be saved. Try again.'),
        captureError: true,
        error,
      });
    },
    // The saved boundary goes into the query's cache, so the page shows it without loading it again. When the catalog
    // is down the response has no models or summary, and the page keeps the last ones.
    writeSaved(boundary) {
      const saved = {
        ...boundary,
        models: boundary.models ?? this.saved.models,
        summary: boundary.summary ?? this.saved.summary,
      };
      // A change made while the save was in flight stays in the draft.
      if (sameDraft(this.draft, this.submitted)) {
        this.draft = draftFromBoundary(saved);
      }
      this.saved = saved;
      this.$apollo.provider.defaultClient.writeQuery({
        query: getModelBoundaryQuery,
        variables: { fullPath: this.fullPath },
        data: { aiModelBoundary: saved },
      });
    },
    async save() {
      this.saveAlert?.dismiss();
      this.saveAlert = null;
      this.saving = true;
      this.submitted = this.draft;

      try {
        const { data } = await this.$apollo.mutate({
          mutation: updateModelBoundaryMutation,
          variables: { input: mutationInput({ fullPath: this.fullPath }, this.submitted) },
          // An error on the catalog fields doesn't undo a save: the saved lists still come back.
          errorPolicy: 'all',
        });
        const payload = data?.aiModelBoundaryUpdate;

        if (payload?.errors.length) {
          this.saveAlert = createAlert({ message: payload.errors.join(' ') });
        } else if (payload?.boundary) {
          this.writeSaved(payload.boundary);
          this.$toast.show(s__('ModelBoundary|Changes saved.'));
        } else {
          // eslint-disable-next-line @gitlab/require-i18n-strings -- Sentry message, not shown to users
          this.onSaveError(new Error('Model governance save returned no boundary'));
        }
      } catch (error) {
        this.onSaveError(error);
      } finally {
        this.saving = false;
        this.submitted = null;
      }
    },
  },
};
</script>

<template>
  <div>
    <page-heading :heading="s__('ModelBoundary|Model governance')">
      <template #description>{{ intro }}</template>
    </page-heading>

    <gl-skeleton-loader v-if="loading" :lines="6" />

    <template v-else-if="!loadFailed">
      <boundary-summary :results="results" />
      <provenance-settings-section
        v-if="showProvenance"
        :models="models"
        :excluded-countries="draft.excludedDeveloperCountries"
        @change="onProvenance"
      />
      <providers-settings-section
        :models="models"
        :blocked-providers="draft.blockedProviders"
        @change="onProvider"
      />
      <families-settings-section
        :models="models"
        :blocked-families="draft.blockedFamilies"
        @change="onFamily"
      />
      <models-settings-block
        :models="models"
        :results="results"
        :draft="draft"
        :full-path="fullPath"
        @toggle="onModel"
        @reason="onReason"
      />
      <save-bar
        :dirty="dirty"
        :saving="saving"
        :after-allowed="afterAllowed"
        :now-allowed="saved.summary.allowed"
        :total="models.length"
        @save="save"
        @cancel="cancel"
      />
    </template>
  </div>
</template>
