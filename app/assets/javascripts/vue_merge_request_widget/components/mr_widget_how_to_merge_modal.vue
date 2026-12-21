<script>
import { GlModal, GlLink, GlSprintf } from '@gitlab/ui';
import { helpPagePath } from '~/helpers/help_page_helper';
import { escapeShellString } from '~/lib/utils/text_utility';
import { __ } from '~/locale';

export default {
  name: 'MrWidgetHowToMergeModal',
  i18n: {
    steps: {
      step1: {
        label: __('Step 1.'),
        help: __("Fetch and check out this merge request's feature branch:"),
      },
      step2: {
        label: __('Step 2.'),
        help: __('Review the changes locally.'),
      },
      step3: {
        label: __('Step 3.'),
        help: __('Resolve any conflicts. %{linkStart}How do I fix them?%{linkEnd}'),
      },
      step4: {
        label: __('Step 4.'),
        help: __('Push the source branch up to GitLab.'),
      },
    },
    protocolHttps: __('HTTPS'),
  },
  components: {
    GlModal,
    GlLink,
    GlSprintf,
  },
  props: {
    isFork: {
      type: Boolean,
      required: false,
      default: false,
    },
    sourceBranch: {
      type: String,
      required: false,
      default: '',
    },
    sourceProjectPath: {
      type: String,
      required: false,
      default: '',
    },
    sourceProjectDefaultUrl: {
      type: String,
      required: false,
      default: '',
    },
    sourceProjectHttpUrl: {
      type: String,
      required: false,
      default: '',
    },
    sourceProjectSshUrl: {
      type: String,
      required: false,
      default: '',
    },
    reviewingDocsPath: {
      type: String,
      required: false,
      default: null,
    },
  },
  data() {
    return {
      resolveConflictsFromCli: helpPagePath('topics/git/git_rebase', {
        anchor: 'resolve-conflicts-from-the-command-line',
      }),
    };
  },
  computed: {
    forkCloneUrls() {
      const urls = [];
      const addUrl = (url) => {
        if (url && !urls.includes(url)) {
          urls.push(url);
        }
      };

      // Prefer the viewer's default (honours Kerberos) then other allowed protocols.
      addUrl(this.sourceProjectDefaultUrl);
      addUrl(this.sourceProjectHttpUrl);
      addUrl(this.sourceProjectSshUrl);

      return urls;
    },
    hasMultipleForkCloneOptions() {
      return this.isFork && this.forkCheckoutOptions.length > 1;
    },
    forkCheckoutOptions() {
      if (!this.isFork) {
        return [];
      }

      return this.forkCloneUrls.map((url) => ({
        label: this.labelForCloneUrl(url),
        commands: this.forkCheckoutCommands(url),
      }));
    },
    mergeInfo1() {
      const escapedOriginBranch = escapeShellString(`origin/${this.sourceBranch}`);

      if (!this.isFork) {
        // eslint-disable-next-line @gitlab/require-i18n-strings
        return `git fetch origin\ngit checkout -b ${this.escapedSourceBranch} ${escapedOriginBranch}`;
      }

      if (this.forkCloneUrls.length === 0) {
        return '';
      }

      return this.forkCheckoutCommands(this.forkCloneUrls[0]);
    },
    mergeInfo2() {
      return this.isFork
        ? `git push "${this.sourceProjectDefaultUrl}" ${this.escapedForkPushBranch}` // eslint-disable-line @gitlab/require-i18n-strings
        : `git push origin ${this.escapedSourceBranch}`; // eslint-disable-line @gitlab/require-i18n-strings
    },
    escapedForkBranch() {
      return escapeShellString(`${this.sourceProjectPath}-${this.sourceBranch}`);
    },
    escapedForkPushBranch() {
      return escapeShellString(
        `${this.sourceProjectPath}-${this.sourceBranch}:${this.sourceBranch}`,
      );
    },
    escapedSourceBranch() {
      return escapeShellString(this.sourceBranch);
    },
  },
  mounted() {
    document.addEventListener('click', (e) => {
      if (e.target.closest('.js-check-out-modal-trigger')) {
        this.$refs.modal.show();
      }
    });
  },
  methods: {
    forkCheckoutCommands(url) {
      // eslint-disable-next-line @gitlab/require-i18n-strings
      return `git fetch "${url}" ${this.escapedSourceBranch}\ngit checkout -b ${this.escapedForkBranch} FETCH_HEAD`;
    },
    // Protocol prefixes identify the clone URL; they are not UI copy.
    /* eslint-disable @gitlab/require-i18n-strings */
    labelForCloneUrl(url) {
      if (url === this.sourceProjectSshUrl || url.startsWith('git@') || url.startsWith('ssh://')) {
        return __('SSH');
      }

      if (
        this.sourceProjectDefaultUrl === url &&
        url !== this.sourceProjectHttpUrl &&
        url !== this.sourceProjectSshUrl
      ) {
        return __('Kerberos');
      }

      if (
        url === this.sourceProjectHttpUrl ||
        url.startsWith('http://') ||
        url.startsWith('https://')
      ) {
        return this.$options.i18n.protocolHttps;
      }

      return this.$options.i18n.protocolHttps;
    },
    /* eslint-enable @gitlab/require-i18n-strings */
  },
};
</script>

<template>
  <gl-modal
    ref="modal"
    modal-id="modal-merge-info"
    :title="__('Check out, review, and resolve locally')"
    :no-enforce-focus="true"
    no-focus-on-show
    no-fade
    hide-footer
  >
    <p>
      <strong>
        {{ $options.i18n.steps.step1.label }}
      </strong>
      {{ $options.i18n.steps.step1.help }}
    </p>
    <template v-if="hasMultipleForkCloneOptions">
      <template v-for="(option, index) in forkCheckoutOptions">
        <p v-if="index > 0" :key="`${option.label}-or`" class="gl-my-3">
          {{ __('or') }}
        </p>
        <p :key="`${option.label}-label`" class="gl-mb-2">
          <strong>{{ option.label }}</strong>
        </p>
        <pre
          :key="`${option.label}-commands`"
          :class="[
            'code code-syntax-highlight-theme highlight js-syntax-highlight gl-rounded-base gl-p-4',
            {
              'gl-rounded-b-none': reviewingDocsPath && index === forkCheckoutOptions.length - 1,
            },
          ]"
          data-testid="how-to-merge-instructions"
          >{{ option.commands }}</pre>
      </template>
    </template>
    <pre
      v-else
      :class="[
        'code code-syntax-highlight-theme highlight js-syntax-highlight gl-rounded-base gl-p-4',
        { 'gl-rounded-b-none': reviewingDocsPath },
      ]"
      data-testid="how-to-merge-instructions"
      >{{ mergeInfo1 }}</pre>
    <p
      v-if="reviewingDocsPath"
      class="-gl-mt-4 gl-rounded-b-base gl-border-1 gl-border-solid gl-border-default gl-px-4 gl-py-3"
    >
      <gl-sprintf
        data-testid="docs-tip"
        :message="
          __(
            '%{strongStart}Tip:%{strongEnd} You can also %{linkStart}check out with merge request ID%{linkEnd}.',
          )
        "
      >
        <template #strong="{ content }">
          <strong>{{ content }}</strong>
        </template>
        <template #link="{ content }">
          <gl-link class="gl-inline-block" :href="reviewingDocsPath" target="_blank">{{
            content
          }}</gl-link>
        </template>
      </gl-sprintf>
    </p>
    <p>
      <strong>
        {{ $options.i18n.steps.step2.label }}
      </strong>
      {{ $options.i18n.steps.step2.help }}
    </p>
    <p>
      <strong>
        {{ $options.i18n.steps.step3.label }}
      </strong>
      <gl-sprintf :message="$options.i18n.steps.step3.help">
        <template #link="{ content }">
          <gl-link class="gl-inline-block" :href="resolveConflictsFromCli">
            {{ content }}
          </gl-link>
        </template>
      </gl-sprintf>
    </p>
    <p>
      <strong>
        {{ $options.i18n.steps.step4.label }}
      </strong>
      {{ $options.i18n.steps.step4.help }}
    </p>
    <pre
      class="code highlight js-syntax-highlight language-shell gl-rounded-base gl-p-4"
      data-testid="how-to-merge-instructions"
      >{{ mergeInfo2 }}</pre>
  </gl-modal>
</template>
