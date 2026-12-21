<script>
import { GlCard, GlLink } from '@gitlab/ui';
import secureIllustrationUrl from '@gitlab/svgs/dist/illustrations/secure-sm.svg?url';
import scanAlertIllustrationUrl from '@gitlab/svgs/dist/illustrations/scan-alert-sm.svg?url';
import secretsIllustrationUrl from '@gitlab/svgs/dist/illustrations/empty-state/empty-secrets-md.svg?url';
import tanukiAiIllustrationUrl from '@gitlab/svgs/dist/illustrations/tanuki-ai-sm.svg?url';
import variablesIllustrationUrl from '@gitlab/svgs/dist/illustrations/variables-sm.svg?url';
import {
  groupSecretsPath,
  groupSecurityConfigurationPath,
  groupSecurityPoliciesPath,
  groupSecurityVulnerabilitiesPath,
} from 'ee/lib/utils/path_helpers/group';
import glFeatureFlagsMixin from '~/vue_shared/mixins/gl_feature_flags_mixin';
import { ROUTE_ENABLE_TRIAGE_AND_REMEDIATION } from './constants';

export default {
  name: 'EnableScannersWhatsNext',
  components: {
    GlCard,
    GlLink,
  },
  mixins: [glFeatureFlagsMixin()],
  inject: ['groupFullPath', 'canReadSecrets', 'canReadSecurityPolicies'],
  props: {
    scannerWizard: {
      type: Boolean,
      required: false,
      default: false,
    },
  },
  computed: {
    triageWizardRouteExists() {
      return Boolean(this.glFeatures.triageAndRemediationProfilesUi);
    },
    cardCount() {
      if (this.scannerWizard) {
        return [
          this.triageWizardRouteExists,
          this.canReadSecurityPolicies,
          this.canReadSecrets,
        ].filter(Boolean).length;
      }
      return this.canReadSecrets ? 3 : 2;
    },
    scannerCoveragePath() {
      return groupSecurityConfigurationPath(this.groupFullPath, { tab: 'scanners' });
    },
    vulnerabilityReportPath() {
      return groupSecurityVulnerabilitiesPath(this.groupFullPath);
    },
    secretsManagerPath() {
      return groupSecretsPath(this.groupFullPath);
    },
    securityPoliciesPath() {
      return groupSecurityPoliciesPath(this.groupFullPath);
    },
  },
  ROUTE_ENABLE_TRIAGE_AND_REMEDIATION,
  secureIllustrationUrl,
  scanAlertIllustrationUrl,
  secretsIllustrationUrl,
  tanukiAiIllustrationUrl,
  variablesIllustrationUrl,
};
</script>
<template>
  <section
    v-if="cardCount"
    class="gl-mt-6"
    :class="{
      '@md/panel:gl-mx-auto': cardCount < 3,
      '@md/panel:gl-w-2/3': cardCount === 2,
      '@md/panel:gl-w-1/3': cardCount === 1,
    }"
  >
    <h2 class="gl-heading-3 gl-mb-2">{{ s__("SecurityConfiguration|What's next?") }}</h2>
    <p v-if="scannerWizard" class="gl-text-subtle">
      {{
        s__('SecurityConfiguration|Increase your coverage further while scanning gets underway.')
      }}
    </p>
    <p v-else class="gl-text-subtle">
      {{ s__('SecurityConfiguration|A few things worth doing while the rollout finishes.') }}
    </p>
    <div
      class="gl-grid gl-gap-5"
      :class="{
        '@md/panel:gl-grid-cols-3': cardCount === 3,
        '@md/panel:gl-grid-cols-2': cardCount === 2,
      }"
    >
      <gl-card
        v-if="scannerWizard && triageWizardRouteExists"
        body-class="gl-flex gl-flex-col gl-items-start gl-gap-3"
        data-testid="triage-wizard-card"
      >
        <template #header>
          <h3 class="gl-m-0 gl-text-base">
            {{ s__('SecurityConfiguration|Automate triage and remediation') }}
          </h3>
        </template>
        <img :src="$options.tanukiAiIllustrationUrl" :alt="''" width="72" height="72" />
        <p class="gl-m-0">
          {{
            s__(
              'SecurityConfiguration|Let GitLab Duo dismiss false positives and open merge requests that fix the vulnerabilities these scanners find.',
            )
          }}
        </p>
        <template #footer>
          <gl-link :to="{ name: $options.ROUTE_ENABLE_TRIAGE_AND_REMEDIATION }">
            {{ s__('SecurityConfiguration|Set up triage and remediation') }}
          </gl-link>
        </template>
      </gl-card>

      <gl-card
        v-if="scannerWizard && canReadSecurityPolicies"
        body-class="gl-flex gl-flex-col gl-items-start gl-gap-3"
        data-testid="policies-card"
      >
        <template #header>
          <h3 class="gl-m-0 gl-text-base">
            {{ s__('SecurityConfiguration|Set policies') }}
          </h3>
        </template>
        <img :src="$options.scanAlertIllustrationUrl" :alt="''" width="72" height="72" />
        <p class="gl-m-0">
          {{
            s__(
              'SecurityConfiguration|Require scans in every pipeline and block merge requests that introduce critical vulnerabilities.',
            )
          }}
        </p>
        <template #footer>
          <gl-link :href="securityPoliciesPath">
            {{ s__('SecurityConfiguration|Configure policies') }}
          </gl-link>
        </template>
      </gl-card>

      <gl-card
        v-if="scannerWizard && canReadSecrets"
        body-class="gl-flex gl-flex-col gl-items-start gl-gap-3"
        data-testid="secrets-manager-card"
      >
        <template #header>
          <h3 class="gl-m-0 gl-text-base">
            {{ s__('SecurityConfiguration|Store secrets in Secrets Manager') }}
          </h3>
        </template>
        <img :src="$options.variablesIllustrationUrl" :alt="''" width="72" height="72" />
        <p class="gl-m-0">
          {{
            s__(
              'SecurityConfiguration|Move CI/CD secrets out of variables and code, so there are fewer secrets to detect in the first place.',
            )
          }}
        </p>
        <template #footer>
          <gl-link :href="secretsManagerPath">
            {{ s__('SecurityConfiguration|Go to Secrets Manager') }}
          </gl-link>
        </template>
      </gl-card>

      <gl-card
        v-if="!scannerWizard"
        body-class="gl-flex gl-flex-col gl-items-start gl-gap-3"
        data-testid="scanner-coverage-card"
      >
        <template #header>
          <h3 class="gl-m-0 gl-text-base">
            {{ s__('SecurityConfiguration|Check scanner coverage') }}
          </h3>
        </template>
        <img :src="$options.secureIllustrationUrl" :alt="''" width="72" height="72" />
        <p class="gl-m-0">
          {{
            s__(
              "SecurityConfiguration|Each capability acts on its scanner's findings, so it has nothing to work on where that scanner isn't running.",
            )
          }}
        </p>
        <template #footer>
          <gl-link :href="scannerCoveragePath">
            {{ s__('SecurityConfiguration|Review scanner coverage') }}
          </gl-link>
        </template>
      </gl-card>

      <gl-card
        v-if="!scannerWizard"
        body-class="gl-flex gl-flex-col gl-items-start gl-gap-3"
        data-testid="vulnerability-report-card"
      >
        <template #header>
          <h3 class="gl-m-0 gl-text-base">
            {{ s__("SecurityConfiguration|Check what's left by hand") }}
          </h3>
        </template>
        <img :src="$options.scanAlertIllustrationUrl" :alt="''" width="72" height="72" />
        <p class="gl-m-0">
          {{
            s__(
              'SecurityConfiguration|Anything below a severity floor, or waiting on an on-demand capability, can be run from the vulnerability report.',
            )
          }}
        </p>
        <template #footer>
          <gl-link :href="vulnerabilityReportPath">
            {{ s__('SecurityConfiguration|Open vulnerability report') }}
          </gl-link>
        </template>
      </gl-card>

      <gl-card
        v-if="!scannerWizard && canReadSecrets"
        body-class="gl-flex gl-flex-col gl-items-start gl-gap-3"
        data-testid="secrets-manager-card"
      >
        <template #header>
          <h3 class="gl-m-0 gl-text-base">
            {{ s__('SecurityConfiguration|Secure your sensitive information') }}
          </h3>
        </template>
        <img :src="$options.secretsIllustrationUrl" :alt="''" width="72" height="72" />
        <p class="gl-m-0">
          {{
            s__(
              'SecurityConfiguration|Use Secrets Manager to store your sensitive credentials, and then safely use them in your processes.',
            )
          }}
        </p>
        <template #footer>
          <gl-link :href="secretsManagerPath">
            {{ s__('SecurityConfiguration|Go to Secrets Manager') }}
          </gl-link>
        </template>
      </gl-card>
    </div>
  </section>
</template>
