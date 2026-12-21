import ArtifactsNoMatchState from './artifacts_no_match_state.vue';

export default {
  component: ArtifactsNoMatchState,
  title:
    'ee/packages_and_registries/artifact_registry/repositories/detail/artifacts_no_match_state',
};

const Template = () => ({
  components: { ArtifactsNoMatchState },
  template: '<artifacts-no-match-state />',
});

export const Default = Template.bind({});
