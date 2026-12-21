<script>
import { GlBadge, GlFormCheckbox, GlFormSelect, GlSprintf, GlTableLite } from '@gitlab/ui';
import { s__, sprintf } from '~/locale';
import SettingsBlock from '~/vue_shared/components/settings/settings_block.vue';
import { REASONS, STATUS_ALLOWED } from '../constants';
import { allowedCount, blockedProvidersOf, blockedWhy, countryName, ruleCovering } from '../utils';

export default {
  name: 'ModelsSettingsBlock',
  components: {
    GlBadge,
    GlFormCheckbox,
    GlFormSelect,
    GlSprintf,
    GlTableLite,
    SettingsBlock,
  },
  props: {
    models: {
      type: Array,
      required: true,
    },
    results: {
      type: Object,
      required: true,
    },
    draft: {
      type: Object,
      required: true,
    },
    fullPath: {
      type: String,
      required: true,
    },
  },
  emits: ['toggle', 'reason'],
  computed: {
    allowed() {
      return allowedCount(this.results);
    },
    counts() {
      return {
        total: this.models.length,
        allowed: this.allowed,
        blocked: this.models.length - this.allowed,
      };
    },
    levels() {
      return [{ setBy: this.fullPath, ...this.draft }];
    },
    blockedProviders() {
      return blockedProvidersOf(this.levels);
    },
  },
  methods: {
    blockedHere(model) {
      return Boolean(this.draft.blockedModels[model.baseModel]);
    },
    coveredByRule(model) {
      return Boolean(ruleCovering(model, this.levels));
    },
    isAllowedHere(model) {
      return !this.blockedHere(model) && !this.coveredByRule(model);
    },
    isProviderBlocked(provider) {
      return this.blockedProviders.has(provider);
    },
    subLine(model) {
      const country = countryName(model.developerCountry);
      if (model.developer && country) {
        return sprintf(
          s__('ModelBoundary|%{developer} · developed in %{country}'),
          {
            developer: model.developer,
            country,
          },
          false,
        );
      }
      if (country) return sprintf(s__('ModelBoundary|Developed in %{country}'), { country }, false);
      return model.developer || '';
    },
    totalText(content) {
      return sprintf(content, { total: this.counts.total }, false);
    },
    result(model) {
      return this.results[model.baseModel];
    },
    isAllowed(model) {
      return this.result(model).status === STATUS_ALLOWED;
    },
    showSetBy(model) {
      const { setBy } = this.result(model);
      return Boolean(setBy) && setBy !== this.fullPath;
    },
    statusWhy(model) {
      return blockedWhy(model, this.result(model), this.draft);
    },
    setByLine(model) {
      return sprintf(
        s__('ModelBoundary|Set by: %{path}'),
        { path: this.result(model).setBy },
        false,
      );
    },
    reasonId(model) {
      return `model-governance-reason-${model.baseModel}`;
    },
    allowLabel(model) {
      return sprintf(s__('ModelBoundary|Allow %{model}'), { model: model.name }, false);
    },
  },
  fields: [
    { key: 'allow', label: s__('ModelBoundary|Allow') },
    { key: 'model', label: s__('ModelBoundary|Model') },
    { key: 'providers', label: s__('ModelBoundary|Providers') },
    { key: 'cost', label: s__('ModelBoundary|Cost') },
    { key: 'status', label: s__('ModelBoundary|Status') },
  ],
  reasons: REASONS,
};
</script>

<template>
  <settings-block
    id="model-governance-models"
    :title="s__('ModelBoundary|Models')"
    data-testid="models-settings-block"
  >
    <template #description>
      <span class="gl-mb-3 gl-block gl-text-default">
        <gl-sprintf
          :message="
            n__(
              'ModelBoundary|%{boldStart}%{total} model%{boldEnd} · %{allowed} allowed · %{blocked} not allowed',
              'ModelBoundary|%{boldStart}%{total} models%{boldEnd} · %{allowed} allowed · %{blocked} not allowed',
              counts.total,
            )
          "
        >
          <template #bold="{ content }"
            ><strong class="gl-text-strong">{{ totalText(content) }}</strong></template
          >
          <template #allowed>{{ counts.allowed }}</template>
          <template #blocked>{{ counts.blocked }}</template>
        </gl-sprintf>
      </span>
      <span class="gl-block">{{
        s__(
          "ModelBoundary|Block a single model when a family is too broad, for example because it costs too much or a provider doesn't offer zero data retention for it. Status shows the result of every rule on this page.",
        )
      }}</span>
    </template>

    <gl-table-lite :items="models" :fields="$options.fields" stacked="md" class="gl-mb-0">
      <template #cell(allow)="{ item }">
        <gl-form-checkbox
          :checked="isAllowedHere(item)"
          :disabled="coveredByRule(item)"
          :aria-label="allowLabel(item)"
          class="[&_.custom-control-input]:gl-z-1"
          @change="$emit('toggle', item.baseModel, Boolean($event))"
        />
      </template>
      <template #cell(model)="{ item }">
        <span class="gl-block gl-font-bold gl-text-strong">{{ item.name }}</span>
        <span class="gl-block gl-text-sm gl-text-subtle">{{ subLine(item) }}</span>
        <div v-if="blockedHere(item)" class="gl-mt-2 gl-flex gl-items-center gl-gap-2">
          <label :for="reasonId(item)" class="gl-mb-0 gl-text-sm gl-font-normal gl-text-subtle">{{
            s__('ModelBoundary|Reason')
          }}</label>
          <gl-form-select
            :id="reasonId(item)"
            :value="draft.blockedModels[item.baseModel]"
            :options="$options.reasons"
            @change="$emit('reason', item.baseModel, $event)"
          />
        </div>
      </template>
      <template #cell(providers)="{ item }">
        <span v-for="(provider, index) in item.providers" :key="provider"
          ><template v-if="index > 0">, </template
          ><s v-if="isProviderBlocked(provider)"
            >{{ provider
            }}<span class="gl-sr-only">&nbsp;{{ s__('ModelBoundary|(blocked)') }}</span></s
          ><template v-else>{{ provider }}</template></span
        >
      </template>
      <template #cell(cost)="{ item }">{{ item.cost || '' }}</template>
      <template #cell(status)="{ item }">
        <gl-badge v-if="isAllowed(item)" variant="success">{{
          s__('ModelBoundary|Allowed')
        }}</gl-badge>
        <template v-else>
          <gl-badge variant="danger">{{ s__('ModelBoundary|Blocked') }}</gl-badge>
          <span class="gl-mt-1 gl-block gl-text-sm gl-text-subtle">{{ statusWhy(item) }}</span>
          <span v-if="showSetBy(item)" class="gl-block gl-text-sm gl-text-subtle">{{
            setByLine(item)
          }}</span>
        </template>
      </template>
    </gl-table-lite>
  </settings-block>
</template>
