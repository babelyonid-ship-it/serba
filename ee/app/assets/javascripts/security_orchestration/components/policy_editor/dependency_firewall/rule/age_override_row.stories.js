import { AGE_PURL_TYPE_LABELS } from '../constants';
import AgeOverrideRow from './age_override_row.vue';

export default {
  component: AgeOverrideRow,
  title:
    'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/age_override_row',
};

const createStory = (ecosystems, days = 7) => ({
  render: () => ({
    components: { AgeOverrideRow },
    data() {
      return {
        row: {
          id: 'example-row',
          newer_than: days,
          entries: ecosystems.map((purlType) => ({ newer_than: days, purl_type: purlType })),
        },
        unusedPurlTypes: Object.keys(AGE_PURL_TYPE_LABELS),
      };
    },
    template:
      '<age-override-row :row="row" :unused-purl-types="unusedPurlTypes" @changed="row = $event" />',
  }),
});

export const SingleEcosystem = createStory(['maven']);
export const MultipleEcosystems = createStory(['maven', 'npm', 'pypi']);
export const ClearedSelection = createStory([]);
export const UnknownEcosystem = createStory(['hex']);
export const MinimumDays = createStory(['npm'], 1);
export const MaximumDays = createStory(['npm'], 365);
export const InvalidDaysFromYaml = createStory(['npm'], 500);
export const QuotedDaysFromYaml = createStory(['npm'], '5');
