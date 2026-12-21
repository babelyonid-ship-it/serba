<script>
import { GlLink, GlSprintf } from '@gitlab/ui';
import { isNil } from 'lodash-es';
import { s__, sprintf } from '~/locale';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import SnippetCodeBlock from '../../../components/snippet_code_block.vue';
import {
  REPOSITORY_FORMAT_DEBIAN,
  REPOSITORY_FORMAT_GO,
  REPOSITORY_FORMAT_HELP_PATHS,
  REPOSITORY_FORMAT_MAVEN,
  REPOSITORY_FORMAT_NPM,
  REPOSITORY_FORMAT_RPM,
  RPM_SOURCE_BUILD_TOOLS,
  SETUP_TOOLS,
} from '../../../constants';
import { installSnippetBlock } from '../../detail/setup_instructions/snippets';
import ToolSelector from '../../detail/setup_instructions/tool_selector.vue';
import { artifactDisplayName, buildRepositoryClientUrl, isRpmSourceBuild } from '../../../utils';
import ChecksumRows from './checksum_rows.vue';

const HELP = {
  [REPOSITORY_FORMAT_DEBIAN]: {
    path: REPOSITORY_FORMAT_HELP_PATHS[REPOSITORY_FORMAT_DEBIAN],
    text: s__(
      'ArtifactRegistry|For more information on the Debian registry, %{linkStart}see the documentation%{linkEnd}.',
    ),
  },
  [REPOSITORY_FORMAT_GO]: {
    path: REPOSITORY_FORMAT_HELP_PATHS[REPOSITORY_FORMAT_GO],
    text: s__(
      'ArtifactRegistry|For more information on the Go registry, %{linkStart}see the documentation%{linkEnd}.',
    ),
  },
  [REPOSITORY_FORMAT_MAVEN]: {
    path: REPOSITORY_FORMAT_HELP_PATHS[REPOSITORY_FORMAT_MAVEN],
    text: s__(
      'ArtifactRegistry|For more information on the Maven registry, %{linkStart}see the documentation%{linkEnd}.',
    ),
  },
  [REPOSITORY_FORMAT_NPM]: {
    path: REPOSITORY_FORMAT_HELP_PATHS[REPOSITORY_FORMAT_NPM],
    text: s__(
      'ArtifactRegistry|For more information on the npm registry, %{linkStart}see the documentation%{linkEnd}.',
    ),
  },
  [REPOSITORY_FORMAT_RPM]: {
    path: REPOSITORY_FORMAT_HELP_PATHS[REPOSITORY_FORMAT_RPM],
    text: s__(
      'ArtifactRegistry|For more information on the RPM registry, %{linkStart}see the documentation%{linkEnd}.',
    ),
  },
};

const BUILD_DETAILS = {
  [REPOSITORY_FORMAT_DEBIAN]: [
    { key: 'suite', label: s__('ArtifactRegistry|Suite') },
    { key: 'component', label: s__('ArtifactRegistry|Component') },
    { key: 'architecture', label: s__('ArtifactRegistry|Architecture') },
    { key: 'fileName', label: s__('ArtifactRegistry|File name') },
    { key: 'sha256', label: s__('ArtifactRegistry|SHA-256'), copyable: true },
  ],
  [REPOSITORY_FORMAT_RPM]: [
    { key: 'epoch', label: s__('ArtifactRegistry|Epoch') },
    { key: 'release', label: s__('ArtifactRegistry|Release') },
    { key: 'architecture', label: s__('ArtifactRegistry|Architecture') },
    { key: 'fileName', label: s__('ArtifactRegistry|File name') },
    { key: 'summary', label: s__('ArtifactRegistry|Summary') },
    { key: 'sha256', label: s__('ArtifactRegistry|SHA-256'), copyable: true },
  ],
};

export default {
  name: 'ArtifactRegistryVersionOverview',
  components: {
    ChecksumRows,
    CrudComponent,
    GlLink,
    GlSprintf,
    SnippetCodeBlock,
    ToolSelector,
  },
  inject: ['slug', 'clientBaseUrl'],
  props: {
    format: {
      type: String,
      required: true,
    },
    name: {
      type: String,
      required: true,
    },
    artifact: {
      type: Object,
      required: false,
      default: null,
    },
    version: {
      type: Object,
      required: true,
    },
  },
  data() {
    return {
      selectedTool: null,
    };
  },
  computed: {
    isSourceBuild() {
      return this.format === REPOSITORY_FORMAT_RPM && isRpmSourceBuild(this.version);
    },
    panelTitle() {
      return this.isSourceBuild
        ? s__('ArtifactRegistry|Download the source package')
        : s__('ArtifactRegistry|Install');
    },
    tools() {
      if (this.isSourceBuild) return RPM_SOURCE_BUILD_TOOLS;

      return SETUP_TOOLS[this.format] ?? [];
    },
    activeTool() {
      const selected = this.tools.find(({ value }) => value === this.selectedTool);

      return selected?.value ?? this.tools[0]?.value ?? '';
    },
    help() {
      return HELP[this.format];
    },
    repositoryUrl() {
      const { clientBaseUrl, slug, format, name } = this;

      return buildRepositoryClientUrl({ clientBaseUrl, slug, format, name });
    },
    coordinates() {
      if (this.format === REPOSITORY_FORMAT_MAVEN) {
        return {
          groupId: this.artifact?.groupId ?? null,
          artifactId: this.artifact?.artifactId ?? null,
        };
      }

      return { packageName: artifactDisplayName(this.artifact, this.format) || null };
    },
    block() {
      const { format, activeTool: tool, name, repositoryUrl, coordinates } = this;

      return installSnippetBlock({
        format,
        tool,
        name,
        repositoryUrl,
        version: this.version.version ?? null,
        epoch: this.version.epoch,
        release: this.version.release,
        architecture: this.version.architecture,
        ...coordinates,
      });
    },
    goChecksums() {
      if (this.format !== REPOSITORY_FORMAT_GO) return [];

      return [
        {
          key: 'zip-h1',
          label: s__('ArtifactRegistry|Module zip (h1)'),
          value: this.version.zipH1,
        },
        {
          key: 'mod-h1',
          label: s__('ArtifactRegistry|go.mod (h1)'),
          value: this.version.modH1,
        },
      ].filter(({ value }) => Boolean(value));
    },
    buildDetails() {
      const fields = BUILD_DETAILS[this.format] ?? [];

      return fields
        .map(({ key, label, copyable = false }) => ({
          key,
          label,
          copyable,
          value: this.version[key],
        }))
        .filter(({ value }) => !isNil(value));
    },
  },
  methods: {
    copyChecksumTitle(label) {
      return sprintf(s__('ArtifactRegistry|Copy %{checksum} checksum'), { checksum: label }, false);
    },
  },
};
</script>

<template>
  <div class="gl-flex gl-flex-col gl-gap-5">
    <crud-component
      :title="panelTitle"
      data-testid="install-panel"
      :body-class="block ? '!gl-p-0' : null"
    >
      <template v-if="block" #actions>
        <tool-selector
          :format="format"
          :tools="tools"
          :selected="activeTool"
          @select="selectedTool = $event"
        />
      </template>

      <snippet-code-block v-if="block" :snippet="block.code" :copy-text="block.copyText" />

      <p v-else-if="isSourceBuild" class="gl-mb-0 gl-text-subtle" data-testid="install-unavailable">
        {{
          s__(
            'ArtifactRegistry|Download instructions are unavailable because the package could not be loaded.',
          )
        }}
      </p>

      <p v-else class="gl-mb-0 gl-text-subtle" data-testid="install-unavailable">
        {{
          s__(
            'ArtifactRegistry|Install instructions are unavailable because the package could not be loaded.',
          )
        }}
      </p>

      <template v-if="help" #footer>
        <p class="gl-mb-0 gl-text-sm gl-text-subtle">
          <gl-sprintf :message="help.text">
            <template #link="{ content }">
              <gl-link :href="help.path">{{ content }}</gl-link>
            </template>
          </gl-sprintf>
        </p>
      </template>
    </crud-component>

    <crud-component
      v-if="goChecksums.length"
      :title="s__('ArtifactRegistry|Checksums')"
      data-testid="go-checksums-panel"
      body-class="!gl-p-0"
    >
      <checksum-rows
        :checksums="goChecksums"
        :copy-title="copyChecksumTitle"
        test-id-prefix="go-checksum"
      />
    </crud-component>

    <crud-component
      v-if="buildDetails.length"
      :title="s__('ArtifactRegistry|Details')"
      data-testid="build-details-panel"
      body-class="!gl-p-0"
    >
      <checksum-rows
        :checksums="buildDetails"
        :copy-title="copyChecksumTitle"
        test-id-prefix="build-detail"
      />
    </crud-component>
  </div>
</template>
