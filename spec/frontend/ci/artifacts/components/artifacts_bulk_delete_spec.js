import { GlSprintf, GlAlert } from '@gitlab/ui';
import mockGetJobArtifactsResponse from 'test_fixtures/graphql/ci/artifacts/graphql/queries/get_job_artifacts.query.graphql.json';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ArtifactsBulkDelete from '~/ci/artifacts/components/artifacts_bulk_delete.vue';
import { I18N_BULK_DELETE_MAX_SELECTED } from '~/ci/artifacts/constants';

describe('ArtifactsBulkDelete component', () => {
  let wrapper;

  const selectedArtifacts = [
    mockGetJobArtifactsResponse.data.project.jobs.nodes[0].artifacts.nodes[0].id,
    mockGetJobArtifactsResponse.data.project.jobs.nodes[0].artifacts.nodes[1].id,
  ];

  const findText = () => wrapper.findByTestId('banner-text').text();
  const findDeleteButton = () => wrapper.findComponentByTestId('bulk-delete-delete-button');
  const findClearButton = () => wrapper.findComponentByTestId('bulk-delete-clear-button');
  const findAlertText = () => wrapper.findComponent(GlAlert).text();

  const createComponent = (props) => {
    wrapper = shallowMountExtended(ArtifactsBulkDelete, {
      propsData: {
        selectedArtifacts,
        isSelectedArtifactsLimitReached: false,
        ...props,
      },
      stubs: { GlSprintf },
    });
  };

  describe('selected artifacts box', () => {
    beforeEach(() => {
      createComponent();
    });

    it('displays selected artifacts count', () => {
      expect(findText()).toContain(String(selectedArtifacts.length));
    });

    describe('when the delete button is clicked', () => {
      beforeEach(() => {
        findDeleteButton().vm.$emit('click');
      });

      it('emits show-bulk-delete-modal event', () => {
        expect(wrapper.emitted('show-bulk-delete-modal')).toBeDefined();
      });
    });

    describe('when the clear button is clicked', () => {
      beforeEach(() => {
        findClearButton().vm.$emit('click');
      });

      it('emits clear-selected-artifacts event', () => {
        expect(wrapper.emitted('clear-selected-artifacts')).toBeDefined();
      });
    });
  });

  describe('when the selected artifacts limit is reached', () => {
    beforeEach(() => {
      createComponent({ isSelectedArtifactsLimitReached: true });
    });

    it('shows an alert', () => {
      expect(findAlertText()).toBe(I18N_BULK_DELETE_MAX_SELECTED);
    });
  });
});
