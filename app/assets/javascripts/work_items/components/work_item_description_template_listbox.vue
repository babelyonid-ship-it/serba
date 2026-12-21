<script>
import {
  GlCollapsibleListbox,
  GlCollapsibleListboxFooter,
  GlCollapsibleListboxFooterButton,
  GlSkeletonLoader,
  GlSprintf,
  GlLink,
} from '@gitlab/ui';
import { debounce } from 'lodash-es';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { formatNumber, n__, s__, sprintf } from '~/locale';
import { helpPagePath } from '~/helpers/help_page_helper';
import workItemDescriptionTemplatesListQuery from '../graphql/work_item_description_templates_list.query.graphql';
import workItemDescriptionTemplatesSearchQuery from '../graphql/work_item_description_templates_search.query.graphql';
import { DEFAULT_DESCRIPTION_TEMPLATE_NAME, SEARCH_DEBOUNCE } from '../constants';

/* eslint-disable @gitlab/require-i18n-strings */
const PROJECT_SETTINGS_TEMPLATE = {
  name: 'Default (Project Settings)',
  displayName: 'Default',
};
/* eslint-enable @gitlab/require-i18n-strings */

const isNameSearchNotAcceptedError = (error) =>
  Boolean(
    error?.graphQLErrors?.some(
      ({ extensions }) =>
        extensions?.code === 'argumentNotAccepted' && extensions?.argumentName === 'nameSearch',
    ),
  );

export default {
  name: 'WorkItemDescriptionTemplateListbox',
  components: {
    GlCollapsibleListbox,
    GlCollapsibleListboxFooter,
    GlCollapsibleListboxFooterButton,
    GlSkeletonLoader,
    GlSprintf,
    GlLink,
  },
  props: {
    fullPath: {
      type: String,
      required: true,
    },
    template: {
      type: Object,
      required: false,
      default: null,
    },
  },
  emits: ['clear', 'reset', 'select-template'],
  data() {
    return {
      templatesConnection: null,
      searchResultsConnection: null,
      templatesMatchingName: [],
      searchTerm: '',
      serverSearchTerm: '',
      failedServerSearchTerm: null,
      isServerSearchAvailable: true,
    };
  },
  apollo: {
    templatesConnection: {
      query: workItemDescriptionTemplatesListQuery,
      variables() {
        return {
          fullPath: this.fullPath,
        };
      },
      update(data) {
        return data.namespace?.workItemDescriptionTemplates ?? null;
      },
      error(e) {
        Sentry.captureException(e);
      },
    },
    searchResultsConnection: {
      query: workItemDescriptionTemplatesSearchQuery,
      variables() {
        return {
          fullPath: this.fullPath,
          nameSearch: this.serverSearchTerm,
        };
      },
      skip() {
        return !this.isServerSearch;
      },
      update(data) {
        return data.namespace?.workItemDescriptionTemplates ?? null;
      },
      error(e) {
        this.handleServerSearchError(e);
        this.failedServerSearchTerm = this.serverSearchTerm;
      },
    },
    templatesMatchingName: {
      query: workItemDescriptionTemplatesSearchQuery,
      variables() {
        return {
          fullPath: this.fullPath,
          nameSearch: this.template.name,
        };
      },
      skip() {
        return !this.shouldSearchTemplateByName;
      },
      update(data) {
        return data.namespace?.workItemDescriptionTemplates?.nodes ?? [];
      },
      error(e) {
        this.handleServerSearchError(e);
      },
    },
  },
  computed: {
    loading() {
      return this.$apollo.queries.templatesConnection.loading;
    },
    isSearchingServer() {
      return this.$apollo.queries.searchResultsConnection.loading;
    },
    toggleText() {
      if (!this.selectedTemplateValue || !this.template?.name) {
        return s__('WorkItem|Choose a template');
      }
      return this.template.name === PROJECT_SETTINGS_TEMPLATE.name
        ? PROJECT_SETTINGS_TEMPLATE.displayName
        : this.template.name;
    },
    descriptionTemplates() {
      return this.templatesConnection?.nodes ?? [];
    },
    hasTemplates() {
      return this.descriptionTemplates.length > 0;
    },
    canSearchOnServer() {
      return (
        Boolean(this.templatesConnection?.pageInfo?.hasNextPage) && this.isServerSearchAvailable
      );
    },
    isServerSearch() {
      return (
        this.canSearchOnServer &&
        Boolean(this.serverSearchTerm) &&
        this.serverSearchTerm !== this.failedServerSearchTerm
      );
    },
    templateList() {
      if (this.isServerSearch) {
        return {
          templates: this.searchResultsConnection?.nodes ?? [],
          isIncomplete: Boolean(this.searchResultsConnection?.pageInfo?.hasNextPage),
        };
      }

      const searchesTermOnServer =
        this.canSearchOnServer && this.searchTerm !== this.failedServerSearchTerm;

      if (searchesTermOnServer || !this.searchTerm) {
        return { templates: this.descriptionTemplates, isIncomplete: this.canSearchOnServer };
      }

      const searchTerm = this.searchTerm.toLowerCase();
      return {
        templates: this.descriptionTemplates.filter(({ name }) =>
          name.toLowerCase().includes(searchTerm),
        ),
        isIncomplete: false,
      };
    },
    showSearchHint() {
      return this.templateList.isIncomplete && !this.isSearchingServer;
    },
    searchHint() {
      const count = this.templateList.templates.length;

      return sprintf(
        n__(
          'WorkItem|Showing %{count} template. Search to find more.',
          'WorkItem|Showing %{count} templates. Search to find more.',
          count,
        ),
        { count: formatNumber(count) },
      );
    },
    hasTemplateNameOnly() {
      return Boolean(this.template?.name) && this.template.projectId === null;
    },
    shouldSearchTemplateByName() {
      return (
        this.hasTemplateNameOnly &&
        this.canSearchOnServer &&
        !this.findTemplateValueByName(this.descriptionTemplates)
      );
    },
    selectedTemplateValue() {
      // When no template is provided, don't select anything in the dropdown
      if (!this.template) {
        return undefined;
      }

      // When template is present with projectId and category, return it serialized
      if (this.template?.projectId && this.template?.category) {
        return this.makeTemplateValue(this.template);
      }

      // When only template name is present, it is likely
      // default or is coming from URL param
      if (this.hasTemplateNameOnly) {
        return (
          this.findTemplateValueByName(this.descriptionTemplates) ??
          this.findTemplateValueByName(this.templatesMatchingName)
        );
      }

      // No matching template name found
      return undefined;
    },
    items() {
      return this.groupTemplates(this.templateList.templates);
    },
  },
  watch: {
    selectedTemplateValue(value) {
      if (value) {
        this.handleSelect(value);
      }
    },
  },
  created() {
    this.setServerSearchTermDebounced = debounce((searchTerm) => {
      this.serverSearchTerm = searchTerm;
      this.failedServerSearchTerm = null;
    }, SEARCH_DEBOUNCE);
  },
  beforeUnmount() {
    this.setServerSearchTermDebounced.cancel();
  },
  methods: {
    groupTemplates(templates) {
      return templates.reduce((groups, current) => {
        const idx = groups.findIndex((group) => group.text === current.category);
        const displayName =
          current.name === PROJECT_SETTINGS_TEMPLATE.name
            ? PROJECT_SETTINGS_TEMPLATE.displayName
            : current.name;
        if (idx > -1) {
          groups[idx].options.push({
            value: this.makeTemplateValue(current),
            text: displayName,
          });
        } else {
          groups.push({
            text: current.category,
            options: [{ value: this.makeTemplateValue(current), text: displayName }],
          });
        }
        return groups;
      }, []);
    },
    findTemplateValueByName(templates) {
      const options = this.groupTemplates(templates).flatMap((group) => group.options);

      // template is set to `default` and options list includes
      // default template as first entry too, so we return that
      if (
        this.template.name === DEFAULT_DESCRIPTION_TEMPLATE_NAME &&
        options[0]?.text === PROJECT_SETTINGS_TEMPLATE.displayName
      ) {
        return options[0].value;
      }

      // Provided template name is not `default`, return the matching template
      return options.find(
        (option) => option.text.toLowerCase() === this.template.name.toLowerCase(),
      )?.value;
    },
    handleSelect(item) {
      const { name, projectId, category } = JSON.parse(item);
      this.$emit('select-template', { name, projectId, category });
    },
    handleSearch(searchTerm) {
      this.searchTerm = searchTerm;

      if (searchTerm) {
        this.setServerSearchTermDebounced(searchTerm);
      } else {
        this.setServerSearchTermDebounced.cancel();
        this.serverSearchTerm = '';
      }
    },
    handleServerSearchError(error) {
      // Only an API without `nameSearch` disables server search; a failed request is retried
      // on the next search.
      if (isNameSearchNotAcceptedError(error)) {
        this.isServerSearchAvailable = false;
      }
      Sentry.captureException(error);
    },
    srOnlyResultsLabel(count) {
      if (!this.showSearchHint) {
        return n__('%d result', '%d results', count);
      }

      return sprintf(
        n__(
          'WorkItem|%{count} result. %{searchHint}',
          'WorkItem|%{count} results. %{searchHint}',
          count,
        ),
        { count: formatNumber(count), searchHint: this.searchHint },
        false,
      );
    },
    handleClear() {
      this.$refs.listbox?.closeAndFocus();
      this.$emit('clear');
    },
    handleReset() {
      this.$refs.listbox?.closeAndFocus();
      this.$emit('reset');
    },
    makeTemplateValue({ name, category, projectId }) {
      return JSON.stringify({ name, category, projectId });
    },
  },
  templateDocsPath: helpPagePath('user/project/description_templates'),
};
</script>

<template>
  <gl-skeleton-loader v-if="loading" />

  <gl-collapsible-listbox
    v-else-if="hasTemplates"
    ref="listbox"
    :items="items"
    :toggle-text="toggleText"
    :header-text="s__('WorkItem|Select template')"
    :selected="selectedTemplateValue"
    :loading="loading"
    :searching="isSearchingServer"
    :sr-only-results-label="srOnlyResultsLabel"
    data-testid="template-dropdown"
    searchable
    block
    class="gl-w-30"
    @select="handleSelect"
    @search="handleSearch"
  >
    <template #list-item="{ item }">
      <span class="gl-break-words" data-testid="template-item">
        {{ item.text }}
      </span>
    </template>
    <template #footer>
      <gl-collapsible-listbox-footer>
        <p
          v-if="showSearchHint"
          class="gl-mb-0 gl-px-4 gl-pt-2 gl-text-sm gl-text-subtle"
          data-testid="template-search-hint"
        >
          {{ searchHint }}
        </p>
        <gl-collapsible-listbox-footer-button data-testid="clear-template" @click="handleClear">
          {{ s__('WorkItem|No template') }}
        </gl-collapsible-listbox-footer-button>
        <gl-collapsible-listbox-footer-button data-testid="reset-template" @click="handleReset">
          {{ s__('WorkItem|Reset template') }}
        </gl-collapsible-listbox-footer-button>
      </gl-collapsible-listbox-footer>
    </template>
  </gl-collapsible-listbox>

  <p v-else data-testid="template-message">
    <gl-sprintf
      :message="
        s__(
          'WorkItem|Add %{linkStart}description templates%{linkEnd} to help your contributors communicate effectively!',
        )
      "
    >
      <template #link="{ content }">
        <gl-link :href="$options.templateDocsPath">
          {{ content }}
        </gl-link>
      </template>
    </gl-sprintf>
  </p>
</template>
