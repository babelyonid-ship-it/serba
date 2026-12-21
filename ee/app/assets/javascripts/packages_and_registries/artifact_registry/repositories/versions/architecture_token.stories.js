import { GlFilteredSearch } from '@gitlab/ui';
import { OPERATORS_IS } from '~/vue_shared/components/filtered_search_bar/constants';
import ArchitectureToken from './architecture_token.vue';

export default {
  component: ArchitectureToken,
  title: 'ee/packages_and_registries/artifact_registry/repositories/versions/architecture_token',
};

const Template =
  ({ architectures, value = [] }) =>
  () => ({
    components: { GlFilteredSearch },
    data() {
      return {
        value,
        tokens: [
          {
            type: 'architecture',
            title: 'Architecture',
            token: ArchitectureToken,
            unique: true,
            operators: OPERATORS_IS,
            architectures,
          },
        ],
      };
    },
    template: `<gl-filtered-search v-model="value" :available-tokens="tokens" terms-as-tokens />`,
  });

export const WithArchitectures = Template({
  architectures: ['aarch64', 'i686', 'noarch', 'x86_64'],
});

export const WithoutArchitectures = Template({ architectures: null });

export const Applied = Template({
  architectures: ['aarch64', 'i686', 'noarch', 'x86_64'],
  value: [{ type: 'architecture', value: { operator: '=', data: 'X86_64' } }],
});
