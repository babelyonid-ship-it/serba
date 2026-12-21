import { GlButton, GlDisclosureDropdownGroup, GlDisclosureDropdownItem, GlModal } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import toast from '~/vue_shared/plugins/global_toast';
import { config } from '~/graphql_shared/issuable_client';
import WorkItemSendToSoftwareFactory from 'ee/work_items/components/work_item_send_to_software_factory.vue';
import workItemSoftwareFactoryQuery from 'ee/work_items/graphql/work_item_software_factory.query.graphql';
import workItemSendToSoftwareFactoryMutation from 'ee/work_items/graphql/work_item_send_to_software_factory.mutation.graphql';
import {
  buildSendToSoftwareFactoryResponse,
  buildSoftwareFactoryResponse,
} from 'ee_else_ce_jest/work_items/mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');
jest.mock('~/vue_shared/plugins/global_toast');

Vue.use(VueApollo);

describe('WorkItemSendToSoftwareFactory', () => {
  let wrapper;
  let apollo;
  let queryHandler;
  let mutationHandler;

  const workItemId = 'gid://gitlab/WorkItem/1';

  const canSendResponse = buildSoftwareFactoryResponse({
    softwareFactory: { canSend: true, inFactory: false },
  });
  const inFactoryResponse = buildSoftwareFactoryResponse({
    softwareFactory: { canSend: false, inFactory: true },
  });

  const createComponent = ({ queryResponse = canSendResponse, props = {} } = {}) => {
    queryHandler = jest.fn().mockReturnValue(queryResponse);
    mutationHandler = jest.fn().mockReturnValue(buildSendToSoftwareFactoryResponse());
    // The real type policies merge `features` widget by widget, as on the page.
    apollo = createControlledMockApollo(
      [
        [workItemSoftwareFactoryQuery, queryHandler],
        [workItemSendToSoftwareFactoryMutation, mutationHandler],
      ],
      {},
      config.cacheConfig,
    );

    wrapper = shallowMountExtended(WorkItemSendToSoftwareFactory, {
      apolloProvider: apollo.apolloProvider,
      propsData: { workItemId, ...props },
    });
  };

  const findButton = () => wrapper.findComponent(GlButton);
  const findModal = () => wrapper.findComponent(GlModal);
  const findDropdownGroup = () => wrapper.findComponent(GlDisclosureDropdownGroup);
  const findDropdownItem = () => wrapper.findComponent(GlDisclosureDropdownItem);

  const primaryEvent = () => ({ preventDefault: jest.fn() });

  const openAndConfirm = async (event = primaryEvent()) => {
    findButton().vm.$emit('click');
    await findModal().vm.$emit('primary', event);
  };

  describe('while the Software Factory state loads', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders nothing', () => {
      expect(findButton().exists()).toBe(false);
    });

    it('requests the state of the work item', () => {
      expect(queryHandler).toHaveBeenCalledWith({ id: workItemId });
    });
  });

  describe.each`
    description                                   | queryResponse
    ${'the Software Factory is not available'}    | ${buildSoftwareFactoryResponse()}
    ${'the work item cannot be sent'}             | ${buildSoftwareFactoryResponse({ softwareFactory: { canSend: false, inFactory: false } })}
    ${'the work item is in the Software Factory'} | ${inFactoryResponse}
  `('when $description', ({ queryResponse }) => {
    beforeEach(async () => {
      createComponent({ queryResponse });
      await apollo.resolveQuery(workItemSoftwareFactoryQuery);
    });

    it('renders nothing', () => {
      expect(findButton().exists()).toBe(false);
    });
  });

  describe('when the state cannot be loaded', () => {
    const error = new Error('Gitaly is unavailable');

    beforeEach(async () => {
      createComponent();
      await apollo.rejectQuery(workItemSoftwareFactoryQuery, error);
    });

    it('renders nothing', () => {
      expect(findButton().exists()).toBe(false);
    });

    it('reports the error to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
    });
  });

  describe('when the work item can be sent', () => {
    beforeEach(async () => {
      createComponent();
      await apollo.resolveQuery(workItemSoftwareFactoryQuery);
    });

    it('renders the button', () => {
      expect(findButton().text()).toBe('Send to Software Factory');
    });

    it('shows the Software Factory icon on the button', () => {
      expect(findButton().props('icon')).toBe('flow-ai');
    });

    it('keeps the confirmation dialog closed', () => {
      expect(findModal().props('visible')).toBe(false);
    });

    it('shows the button only from the `md` panel width', () => {
      expect(findButton().classes()).toEqual(
        expect.arrayContaining(['gl-hidden', '@md/panel:gl-inline-flex']),
      );
    });

    it('renders no dropdown item', () => {
      expect(findDropdownItem().exists()).toBe(false);
    });

    describe('when a later state check fails', () => {
      beforeEach(async () => {
        apollo.client.refetchQueries({ include: [workItemSoftwareFactoryQuery] }).catch(() => {});
        await apollo.rejectQuery(workItemSoftwareFactoryQuery, new Error('Gitaly error'));
      });

      it('hides the button', () => {
        expect(findButton().exists()).toBe(false);
      });
    });

    describe('when the button is clicked', () => {
      beforeEach(() => {
        findButton().vm.$emit('click');
      });

      it('opens the confirmation dialog', () => {
        expect(findModal().props()).toMatchObject({
          visible: true,
          title: 'Send to Software Factory?',
          actionPrimary: {
            text: 'Send',
            attributes: { variant: 'confirm', loading: false },
          },
          actionCancel: { text: 'Cancel', attributes: { disabled: false } },
        });
      });

      it('explains what a send does', () => {
        const text = findModal().text();

        expect(text).not.toContain('Before you send this work item, note:');
        expect(text).toContain(
          'You cannot turn off AI planning for this work item after you send it.',
        );
        expect(text).toContain(
          'You cannot stop the Software Factory. To stop work, cancel each session.',
        );
        expect(text).toContain('GitLab Duo Developer starts work if the workplan is ready.');
      });

      it('does not send the work item', () => {
        expect(mutationHandler).not.toHaveBeenCalled();
      });
    });

    describe('when the send is confirmed', () => {
      let event;

      beforeEach(async () => {
        event = primaryEvent();
        await openAndConfirm(event);
      });

      it('sends the work item', () => {
        expect(mutationHandler).toHaveBeenCalledWith({ input: { id: workItemId } });
      });

      it('keeps the dialog open while the send runs', () => {
        expect(event.preventDefault).toHaveBeenCalled();
        expect(findModal().props('visible')).toBe(true);
      });

      it('shows the send action as loading and disables cancel', () => {
        expect(findModal().props('actionPrimary').attributes.loading).toBe(true);
        expect(findModal().props('actionCancel').attributes.disabled).toBe(true);
      });

      it('shows the button as loading', () => {
        expect(findButton().props('loading')).toBe(true);
      });

      describe.each(['headerclose', 'esc', 'backdrop'])(
        'and the user closes the dialog with %s',
        (trigger) => {
          let hideEvent;

          beforeEach(() => {
            hideEvent = { trigger, preventDefault: jest.fn() };
            findModal().vm.$emit('hide', hideEvent);
          });

          it('keeps the dialog open', () => {
            expect(hideEvent.preventDefault).toHaveBeenCalled();
          });
        },
      );

      describe('and the dialog closes without a trigger', () => {
        let hideEvent;

        beforeEach(() => {
          hideEvent = { trigger: null, preventDefault: jest.fn() };
          findModal().vm.$emit('hide', hideEvent);
        });

        it('lets the dialog close', () => {
          expect(hideEvent.preventDefault).not.toHaveBeenCalled();
        });
      });

      describe('and the send action is confirmed again', () => {
        beforeEach(async () => {
          await findModal().vm.$emit('primary', primaryEvent());
        });

        it('sends once', () => {
          expect(mutationHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe('when the send succeeds', () => {
        beforeEach(async () => {
          queryHandler.mockReturnValue(inFactoryResponse);
          await apollo.resolveMutation(workItemSendToSoftwareFactoryMutation);
        });

        it('requests the state of the work item again', () => {
          expect(queryHandler).toHaveBeenCalledTimes(2);
        });

        it('closes the dialog', () => {
          expect(findModal().props('visible')).toBe(false);
        });

        it('confirms the send in a toast', () => {
          expect(toast).toHaveBeenCalledWith('Work item sent to the Software Factory.');
        });

        it('hides the button before the state arrives', () => {
          expect(findButton().exists()).toBe(false);
        });

        it('keeps the earlier `canSend` next to the `inFactory` of the send', () => {
          expect(
            apollo.client.readQuery({
              query: workItemSoftwareFactoryQuery,
              variables: { id: workItemId },
            }).workItem.features.agentPlan.softwareFactory,
          ).toEqual({ __typename: 'WorkItemSoftwareFactory', canSend: true, inFactory: true });
        });

        describe('when the new state arrives', () => {
          const cachedFeatures = () =>
            apollo.client.cache.extract()[`WorkItem:${workItemId}`].features;

          beforeEach(async () => {
            await apollo.resolveQuery(workItemSoftwareFactoryQuery);
          });

          it('hides the button', () => {
            expect(findButton().exists()).toBe(false);
          });

          it('keeps the features that the send wrote', () => {
            expect(cachedFeatures().agentPlan.aiPlanningEnabled).toBe(true);
            expect(cachedFeatures().status.status).toEqual({
              __ref: 'WorkItemStatus:gid://gitlab/WorkItems::Statuses::SystemDefined::Status/2',
            });
          });

          it('emits no error', () => {
            expect(wrapper.emitted('error')).toBeUndefined();
          });
        });

        describe('when the new state cannot be loaded', () => {
          beforeEach(async () => {
            await apollo.rejectQuery(workItemSoftwareFactoryQuery, new Error('Gitaly error'));
          });

          it('hides the button', () => {
            expect(findButton().exists()).toBe(false);
          });

          it('reports the error to Sentry once', () => {
            expect(Sentry.captureException).toHaveBeenCalledTimes(1);
          });

          it('emits no error', () => {
            expect(wrapper.emitted('error')).toBeUndefined();
          });
        });
      });

      describe('when the send is refused', () => {
        beforeEach(async () => {
          await apollo.resolveMutation(
            workItemSendToSoftwareFactoryMutation,
            buildSendToSoftwareFactoryResponse({
              errors: ['No active automation starts on the triage status Start.', 'Second reason.'],
            }),
          );
        });

        it('emits the reasons', () => {
          expect(wrapper.emitted('error')).toEqual([
            ['No active automation starts on the triage status Start.\nSecond reason.'],
          ]);
        });

        it('does not request the state again', () => {
          expect(queryHandler).toHaveBeenCalledTimes(1);
        });

        it('closes the dialog', () => {
          expect(findModal().props('visible')).toBe(false);
        });

        it('shows no toast', () => {
          expect(toast).not.toHaveBeenCalled();
        });

        it('keeps the button', () => {
          expect(findButton().exists()).toBe(true);
        });

        it('keeps the button available', () => {
          expect(findButton().props('loading')).toBe(false);
        });

        describe('and the user closes the dialog with esc', () => {
          let hideEvent;

          beforeEach(() => {
            hideEvent = { trigger: 'esc', preventDefault: jest.fn() };
            findModal().vm.$emit('hide', hideEvent);
          });

          it('lets the dialog close', () => {
            expect(hideEvent.preventDefault).not.toHaveBeenCalled();
          });
        });
      });

      describe('when the request fails', () => {
        const error = new Error('Too many requests');

        beforeEach(async () => {
          await apollo.rejectMutation(workItemSendToSoftwareFactoryMutation, error);
        });

        it('shows no toast', () => {
          expect(toast).not.toHaveBeenCalled();
        });

        it('emits a generic error', () => {
          expect(wrapper.emitted('error')).toEqual([
            ['Could not send the work item to the Software Factory. Try again.'],
          ]);
        });

        it('reports the error to Sentry', () => {
          expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
        });

        it('closes the dialog', () => {
          expect(findModal().props('visible')).toBe(false);
        });

        it('keeps the button available', () => {
          expect(findButton().props('loading')).toBe(false);
        });
      });
    });
  });
  describe('when shown as a dropdown item', () => {
    describe.each`
      description                                   | queryResponse
      ${'the work item cannot be sent'}             | ${buildSoftwareFactoryResponse({ softwareFactory: { canSend: false, inFactory: false } })}
      ${'the work item is in the Software Factory'} | ${inFactoryResponse}
    `('when $description', ({ queryResponse }) => {
      beforeEach(async () => {
        createComponent({ queryResponse, props: { showAsDropdownItem: true } });
        await apollo.resolveQuery(workItemSoftwareFactoryQuery);
      });

      it('renders nothing', () => {
        expect(findDropdownGroup().exists()).toBe(false);
        expect(findDropdownItem().exists()).toBe(false);
      });
    });

    describe('when the state cannot be loaded', () => {
      beforeEach(async () => {
        createComponent({ props: { showAsDropdownItem: true } });
        await apollo.rejectQuery(workItemSoftwareFactoryQuery, new Error('Gitaly is unavailable'));
      });

      it('renders nothing', () => {
        expect(findDropdownGroup().exists()).toBe(false);
        expect(findDropdownItem().exists()).toBe(false);
      });
    });

    describe('when the work item can be sent', () => {
      beforeEach(async () => {
        createComponent({ props: { showAsDropdownItem: true } });
        await apollo.resolveQuery(workItemSoftwareFactoryQuery);
      });

      it('renders the item and no button', () => {
        expect(findDropdownItem().props('item')).toEqual({ text: 'Send to Software Factory' });
        expect(findButton().exists()).toBe(false);
      });

      it('renders the item in its own group that is hidden from the `md` panel width', () => {
        expect(findDropdownGroup().findComponent(GlDisclosureDropdownItem).exists()).toBe(true);
        expect(findDropdownGroup().props()).toMatchObject({
          bordered: true,
          borderPosition: 'bottom',
        });
        expect(findDropdownGroup().classes()).toContain('@md/panel:gl-hidden');
      });

      it('keeps the confirmation dialog closed', () => {
        expect(findModal().props('visible')).toBe(false);
      });

      it('shows the Software Factory icon on the item', () => {
        expect(findDropdownItem().attributes('icon')).toBe('flow-ai');
      });

      describe('when the item is selected', () => {
        beforeEach(() => {
          findDropdownItem().vm.$emit('action');
        });

        it('opens the confirmation dialog', () => {
          expect(findModal().props('visible')).toBe(true);
        });

        it('emits `dropdown-action`', () => {
          expect(wrapper.emitted('dropdown-action')).toHaveLength(1);
        });

        it('does not send the work item', () => {
          expect(mutationHandler).not.toHaveBeenCalled();
        });
      });

      describe('when the dialog is hidden', () => {
        beforeEach(() => {
          findModal().vm.$emit('hidden');
        });

        it('emits `modal-hidden`', () => {
          expect(wrapper.emitted('modal-hidden')).toHaveLength(1);
        });
      });

      describe('when the send is confirmed', () => {
        let event;

        beforeEach(async () => {
          event = primaryEvent();
          findDropdownItem().vm.$emit('action');
          await findModal().vm.$emit('primary', event);
        });

        it('sends the work item', () => {
          expect(mutationHandler).toHaveBeenCalledWith({ input: { id: workItemId } });
        });

        it('keeps the dialog open while the send runs', () => {
          expect(event.preventDefault).toHaveBeenCalled();
          expect(findModal().props('visible')).toBe(true);
        });

        describe('when the item is selected again', () => {
          beforeEach(async () => {
            findModal().vm.$emit('change', false);
            await nextTick();
            findDropdownItem().vm.$emit('action');
            await nextTick();
          });

          it('does not open the confirmation dialog', () => {
            expect(findModal().props('visible')).toBe(false);
          });

          it('does not emit `dropdown-action` again', () => {
            expect(wrapper.emitted('dropdown-action')).toHaveLength(1);
          });
        });

        describe('when the send succeeds', () => {
          beforeEach(async () => {
            queryHandler.mockReturnValue(inFactoryResponse);
            await apollo.resolveMutation(workItemSendToSoftwareFactoryMutation);
          });

          it('confirms the send in a toast', () => {
            expect(toast).toHaveBeenCalledWith('Work item sent to the Software Factory.');
          });

          it('removes the item and its group', () => {
            expect(findDropdownGroup().exists()).toBe(false);
            expect(findDropdownItem().exists()).toBe(false);
          });
        });
      });
    });
  });
});
