import { GlTabs } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import AuditEventsApp from 'ee/audit_events/components/audit_events_app.vue';
import Tracking from '~/tracking';

describe('AuditEventsApp', () => {
  let wrapper;

  const findTabs = () => wrapper.findComponent(GlTabs);
  const findStreamsTab = () => wrapper.findComponentByTestId('streams-tab');

  const createComponent = (provide = { isProject: false, showStreams: false }) => {
    wrapper = shallowMountExtended(AuditEventsApp, {
      provide,
    });
  };

  beforeEach(() => {
    jest.spyOn(Tracking, 'event');
  });

  describe('tabs', () => {
    describe.each`
      isProject | showStreams | showTabs
      ${true}   | ${true}     | ${false}
      ${true}   | ${false}    | ${false}
      ${false}  | ${true}     | ${true}
      ${false}  | ${false}    | ${false}
    `(
      'when isProject is $isProject and showStreams $showStreams',
      ({ isProject, showStreams, showTabs }) => {
        beforeEach(() => {
          createComponent({ isProject, showStreams });
        });

        it(`${showTabs ? 'shows' : 'does not show'} the tabs`, () => {
          expect(findTabs().exists()).toBe(showTabs);
        });
      },
    );

    describe('when the streaming tab is clicked', () => {
      beforeEach(() => {
        createComponent({ isProject: false, showStreams: true });

        findStreamsTab().vm.$emit('click');
      });

      it('sends tracking data', () => {
        expect(Tracking.event).toHaveBeenCalledWith(undefined, 'click_tab', {
          label: 'audit_events_streams_tab',
        });
      });
    });
  });
});
