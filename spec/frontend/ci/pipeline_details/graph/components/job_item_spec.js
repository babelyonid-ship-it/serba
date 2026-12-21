import MockAdapter from 'axios-mock-adapter';
import { nextTick } from 'vue';
import { GlModal, hideGlTooltip } from '@gitlab/ui';
import JobItem from '~/ci/pipeline_details/graph/components/job_item.vue';
import JobSourceBadge from '~/ci/job_details/components/job_source_badge.vue';
import axios from '~/lib/utils/axios_utils';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';
import ActionComponent from '~/ci/common/private/job_action_component.vue';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';

import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import {
  delayedJob,
  bridgeJob,
  mockJob,
  mockJobWithoutDetails,
  mockJobWithUnauthorizedAction,
  mockFailedJob,
  triggerJob,
  triggerJobWithRetryAction,
  triggerManualJob,
} from '../mock_data';

describe('pipeline graph job item', () => {
  useLocalStorageSpy();

  let wrapper;
  let mockAxios;

  const findActionVueComponent = () => wrapper.findComponent(ActionComponent);
  const findActionComponent = () => wrapper.findComponentByTestId('ci-action-button');
  // job_item.vue passes a bare `disabled` attribute to ActionComponent, which declares no
  // such prop. Vue 2 applies it straight to the DOM node, so it never reaches GlButton's
  // `disabled` prop and stays a native attribute. Vue 3 resolves it into the prop, so
  // GlButton renders `aria-disabled` instead. Accept either signal.
  const isActionComponentDisabled = () => {
    const action = findActionComponent();

    return (
      action.attributes('disabled') !== undefined || action.attributes('aria-disabled') === 'true'
    );
  };
  const findJobItemContent = () => wrapper.findByTestId('ci-job-item-content');
  const findJobNameRow = () => wrapper.findByTestId('job-name-row');
  const findStageName = () => wrapper.findByTestId('stage-name-in-job');
  const findBadge = () => wrapper.findByTestId('job-bridge-badge');
  const findJobSourceBadge = () => wrapper.findComponent(JobSourceBadge);
  const findJobCiIcon = () => wrapper.findComponent(CiIcon);
  const findModal = () => wrapper.findComponent(GlModal);

  const clickOnModalPrimaryBtn = () => findModal().vm.$emit('primary');
  const clickOnModalCancelBtn = () => findModal().vm.$emit('hide');
  const clickOnModalCloseBtn = () => findModal().vm.$emit('close');

  const myCustomClass1 = 'my-class-1';
  const myCustomClass2 = 'my-class-2';

  const createWrapper = ({ mountFn = mountExtended, props, ...options } = {}) => {
    wrapper = mountFn(JobItem, {
      propsData: {
        job: mockJob,
        ...props,
      },
      stubs: {
        CiIcon,
        GlModal: stubComponent(GlModal),
      },
      ...options,
    });
  };

  const triggerActiveClass = 'gl-shadow-x0-y0-b3-s1-blue-500';

  beforeEach(() => {
    mockAxios = new MockAdapter(axios);
  });

  afterEach(() => {
    mockAxios.restore();
  });

  describe('name with link', () => {
    it('should render the job name and status with a link', async () => {
      createWrapper();

      await nextTick();
      const link = findJobItemContent();

      expect(link.element.tagName).toBe('A');
      expect(link.attributes('href')).toBe(mockJob.status.detailsPath);

      expect(link.attributes('title')).toBe('passed');

      expect(findJobCiIcon().exists()).toBe(true);
      expect(findJobCiIcon().find('[data-testid="status_success_borderless-icon"]').exists()).toBe(
        true,
      );

      expect(wrapper.text()).toContain(mockJob.name);
    });

    it('should use deployment details path as the details path for manual bridge jobs', () => {
      createWrapper({ props: { job: bridgeJob } });

      expect(findJobItemContent().attributes('href')).toBe(bridgeJob.status.deploymentDetailsPath);
    });
  });

  describe('name without link', () => {
    beforeEach(() => {
      createWrapper({
        props: {
          job: mockJobWithoutDetails,
          cssClassJobName: 'css-class-job-name',
          jobHovered: 'test',
        },
      });
    });

    it('should render status and name', () => {
      expect(findJobCiIcon().exists()).toBe(true);
      expect(findJobCiIcon().find('[data-testid="status_success_borderless-icon"]').exists()).toBe(
        true,
      );

      expect(findJobItemContent().element.tagName).toBe('DIV');
      expect(wrapper.text()).toContain(mockJobWithoutDetails.name);
    });

    it('should apply hover class and provided class name', () => {
      expect(wrapper.find('.css-class-job-name').exists()).toBe(true);
    });
  });

  describe('name when is-link is false', () => {
    beforeEach(() => {
      createWrapper({
        props: {
          isLink: false,
        },
      });
    });

    it('should render status and name', () => {
      expect(findJobCiIcon().exists()).toBe(true);
      expect(findJobCiIcon().find('[data-testid="status_success_borderless-icon"]').exists()).toBe(
        true,
      );

      expect(wrapper.text()).toContain(mockJob.name);
    });
  });

  describe('CiIcon', () => {
    it('should not render a link', () => {
      createWrapper();

      expect(findJobCiIcon().exists()).toBe(true);
      expect(findJobCiIcon().props('useLink')).toBe(false);
    });
  });

  describe('action icon', () => {
    it('should render the action icon', () => {
      createWrapper();

      const actionComponent = findActionComponent();

      expect(actionComponent.exists()).toBe(true);
      expect(actionComponent.props('actionIcon')).toBe('retry');
      expect(isActionComponentDisabled()).toBe(false);
    });

    describe('when user cannot run the action', () => {
      let actionComponent;

      beforeEach(() => {
        createWrapper({
          props: {
            job: mockJobWithUnauthorizedAction,
          },
        });

        actionComponent = findActionComponent();
      });

      it('should render disabled action icon', () => {
        expect(actionComponent.exists()).toBe(true);
        expect(actionComponent.props('actionIcon')).toBe('stop');
        expect(isActionComponentDisabled()).toBe(true);
      });
    });

    describe('when the user cannot run a manual play action', () => {
      const createBlockedPlayJob = (hasOutdatedDeployment) => ({
        ...mockJobWithUnauthorizedAction,
        name: 'deploy-production',
        hasOutdatedDeployment,
        status: {
          ...mockJobWithUnauthorizedAction.status,
          label: 'manual play action (not allowed)',
        },
      });

      describe('and a newer deployment blocks the job', () => {
        beforeEach(() => {
          createWrapper({ props: { job: createBlockedPlayJob(true) } });
        });

        it('names the outdated deployment on the disabled action', () => {
          expect(isActionComponentDisabled()).toBe(true);
          expect(findActionComponent().props('tooltipText')).toBe(
            'A newer deployment has already run.',
          );
        });
      });

      describe.each([false, null, undefined])(
        'and hasOutdatedDeployment is %s',
        (hasOutdatedDeployment) => {
          beforeEach(() => {
            createWrapper({ props: { job: createBlockedPlayJob(hasOutdatedDeployment) } });
          });

          it('keeps the permission message on the disabled action', () => {
            expect(isActionComponentDisabled()).toBe(true);
            expect(findActionComponent().props('tooltipText')).toBe(
              'You are not authorized to run this manual job',
            );
          });
        },
      );
    });

    describe('when job has passed but can be run again', () => {
      beforeEach(() => {
        createWrapper({ props: { job: mockJob } });
      });

      it('sets the action icon tooltip text to Run again', () => {
        expect(findActionComponent().props('tooltipText')).toBe('Run again');
      });
    });

    describe('when job has failed and can be retried', () => {
      beforeEach(() => {
        createWrapper({ props: { job: mockFailedJob } });
      });

      it('sets the action icon tooltip text to Retry', () => {
        expect(findActionComponent().props('tooltipText')).toBe('Retry');
      });
    });

    describe('when the action is focused', () => {
      beforeEach(async () => {
        createWrapper();

        await wrapper.findComponent(ActionComponent).vm.$emit('focus');
      });

      it('hides tooltips', () => {
        expect(hideGlTooltip).toHaveBeenCalledTimes(1);
        expect(hideGlTooltip).toHaveBeenCalledWith();
      });
    });

    describe('spacing', () => {
      it('reserves room next to the job name', () => {
        createWrapper();

        expect(findJobNameRow().classes('gl-pr-6')).toBe(true);
      });

      describe('when the user cannot run the action', () => {
        beforeEach(() => {
          createWrapper({ props: { job: mockJobWithUnauthorizedAction } });
        });

        it('reserves room', () => {
          expect(findJobNameRow().classes('gl-pr-6')).toBe(true);
        });
      });

      describe('when there is no action icon', () => {
        beforeEach(() => {
          createWrapper({ props: { job: mockJobWithoutDetails } });
        });

        it('does not reserve room', () => {
          expect(findActionComponent().exists()).toBe(false);
          expect(findJobNameRow().classes('gl-pr-6')).toBe(false);
        });
      });

      it('reserves room next to the stage name', () => {
        createWrapper({ props: { stageName: 'build' } });

        expect(findStageName().classes('gl-pr-6')).toBe(true);
      });

      describe('when there is no action icon and a stage name', () => {
        beforeEach(() => {
          createWrapper({ props: { job: mockJobWithoutDetails, stageName: 'build' } });
        });

        it('does not reserve room next to the stage name', () => {
          expect(findStageName().classes('gl-pr-6')).toBe(false);
        });
      });
    });
  });

  describe('job style', () => {
    beforeEach(() => {
      createWrapper({
        props: {
          job: mockJob,
          cssClassJobName: 'css-class-job-name',
        },
      });
    });

    it('should render provided class name', () => {
      expect(findJobItemContent().classes()).toContain('css-class-job-name');
    });

    it('does not show a badge on the job item', () => {
      expect(findBadge().exists()).toBe(false);
    });

    it('does not apply the trigger job class', () => {
      expect(findJobItemContent().classes()).not.toContain('gl-rounded-lg');
    });
  });

  describe('status label', () => {
    describe('when it is not provided', () => {
      beforeEach(() => {
        createWrapper({
          props: {
            job: {
              id: 4258,
              name: 'test',
              status: {
                icon: 'status_success',
              },
            },
          },
        });
      });

      it('should not render status label', () => {
        expect(findJobItemContent().attributes('title')).toBe(undefined);
      });
    });

    describe('when it is provided', () => {
      beforeEach(() => {
        createWrapper({
          props: {
            job: {
              id: 4259,
              name: 'test',
              status: {
                icon: 'status_success',
                label: 'success',
                tooltip: 'success',
              },
            },
          },
        });
      });

      it('should render status label', () => {
        expect(findJobItemContent().attributes('title')).toBe('success');
      });
    });
  });

  describe('for delayed job', () => {
    it('displays remaining time in tooltip', () => {
      createWrapper({
        props: {
          job: delayedJob,
        },
      });

      expect(findJobItemContent().attributes('title')).toBe(`delayed manual action (00:00:00)`);
    });
  });

  describe('trigger job', () => {
    describe('card', () => {
      beforeEach(() => {
        createWrapper({
          props: {
            job: triggerJob,
          },
        });
      });

      it('shows a badge on the job item', () => {
        expect(findBadge().exists()).toBe(true);
        expect(findBadge().text()).toBe('trigger job');
      });

      it('applies a rounded corner style instead of the usual pill shape', () => {
        expect(findJobItemContent().classes()).toContain('gl-rounded-lg');
      });
    });

    describe('when retrying', () => {
      const mockToastShow = jest.fn();

      beforeEach(async () => {
        createWrapper({
          mountFn: shallowMountExtended,
          props: {
            skipRetryModal: true,
            job: triggerJobWithRetryAction,
          },
          mocks: {
            $toast: {
              show: mockToastShow,
            },
          },
        });

        await findActionVueComponent().vm.$emit('pipeline-action-request-complete');
        await nextTick();
      });

      it('shows a toast message that the downstream is being created', () => {
        expect(mockToastShow).toHaveBeenCalledTimes(1);
      });
    });

    describe('highlighting', () => {
      describe.each`
        job                      | jobName                       | expanded
        ${mockJob}               | ${mockJob.name}               | ${true}
        ${mockJobWithoutDetails} | ${mockJobWithoutDetails.name} | ${true}
      `('when downstream is expanded for $jobName', ({ job, jobName, expanded }) => {
        beforeEach(() => {
          createWrapper({
            props: {
              job,
              pipelineExpanded: { jobName, expanded },
            },
          });
        });

        it('highlights the trigger job', () => {
          expect(findJobItemContent().classes()).toContain(triggerActiveClass);
        });
      });

      describe.each`
        job                      | jobName                       | expanded
        ${mockJob}               | ${mockJob.name}               | ${false}
        ${mockJobWithoutDetails} | ${mockJobWithoutDetails.name} | ${false}
      `('when downstream is not expanded for $jobName', ({ job, jobName, expanded }) => {
        beforeEach(() => {
          createWrapper({
            props: {
              job,
              pipelineExpanded: { jobName, expanded },
            },
          });
        });

        it('does not highlight the trigger job', () => {
          expect(findJobItemContent().classes()).not.toContain(triggerActiveClass);
        });
      });
    });
  });

  describe('job classes', () => {
    it('job class is shown', () => {
      createWrapper({
        props: {
          job: mockJob,
          cssClassJobName: 'my-class',
        },
      });

      const jobLinkEl = findJobItemContent();

      expect(jobLinkEl.classes()).toContain('my-class');

      expect(jobLinkEl.classes()).not.toContain(triggerActiveClass);
    });

    it('job class is shown, along with hover', () => {
      createWrapper({
        props: {
          job: mockJob,
          cssClassJobName: 'my-class',
          sourceJobHovered: mockJob.name,
        },
      });

      const jobLinkEl = findJobItemContent();

      expect(jobLinkEl.classes()).toContain('my-class');
      expect(jobLinkEl.classes()).toContain(triggerActiveClass);
    });

    it('multiple job classes are shown', () => {
      createWrapper({
        props: {
          job: mockJob,
          cssClassJobName: [myCustomClass1, myCustomClass2],
        },
      });

      const jobLinkEl = findJobItemContent();

      expect(jobLinkEl.classes()).toContain(myCustomClass1);
      expect(jobLinkEl.classes()).toContain(myCustomClass2);

      expect(jobLinkEl.classes()).not.toContain(triggerActiveClass);
    });

    it('multiple job classes are shown conditionally', () => {
      createWrapper({
        props: {
          job: mockJob,
          cssClassJobName: { [myCustomClass1]: true, [myCustomClass2]: true },
        },
      });

      const jobLinkEl = findJobItemContent();

      expect(jobLinkEl.classes()).toContain(myCustomClass1);
      expect(jobLinkEl.classes()).toContain(myCustomClass2);

      expect(jobLinkEl.classes()).not.toContain(triggerActiveClass);
    });

    it('multiple job classes are shown, along with a hover', () => {
      createWrapper({
        props: {
          job: mockJob,
          cssClassJobName: [myCustomClass1, myCustomClass2],
          sourceJobHovered: mockJob.name,
        },
      });

      const jobLinkEl = findJobItemContent();

      expect(jobLinkEl.classes()).toContain(myCustomClass1);
      expect(jobLinkEl.classes()).toContain(myCustomClass2);
      expect(jobLinkEl.classes()).toContain(triggerActiveClass);
    });
  });

  describe('job source badge', () => {
    it('renders JobSourceBadge in compact mode with the job source', () => {
      createWrapper({
        props: {
          job: { ...mockJob, source: 'scan_execution_policy' },
        },
      });

      expect(findJobSourceBadge().exists()).toBe(true);
      expect(findJobSourceBadge().props('source')).toBe('scan_execution_policy');
      expect(findJobSourceBadge().props('compact')).toBe(true);
    });

    it('does not render JobSourceBadge for regular jobs with null source', () => {
      createWrapper();

      expect(findJobSourceBadge().exists()).toBe(false);
    });
  });

  describe('confirmation modal', () => {
    describe('when clicking on the action component', () => {
      describe.each`
        skipRetryModal | exists   | visibilityText
        ${false}       | ${true}  | ${'shows'}
        ${true}        | ${false} | ${'hides'}
      `(
        'when `skipRetryModal` is $skipRetryModal',
        ({ exists, skipRetryModal, visibilityText }) => {
          beforeEach(async () => {
            createWrapper({
              props: {
                skipRetryModal,
                job: triggerJobWithRetryAction,
              },
            });
            await findActionComponent().trigger('click');
          });

          it(`${visibilityText} the modal`, () => {
            expect(findModal().exists()).toBe(exists);
          });
        },
      );

      describe.each`
        confirmationMessage | exists   | visibilityText
        ${'exist'}          | ${true}  | ${'shows'}
        ${null}             | ${false} | ${'hides'}
      `(
        'when `confirmationMessage` is $confirmationMessage',
        ({ exists, confirmationMessage, visibilityText }) => {
          beforeEach(async () => {
            const triggerJobWithConfirmationMessage = JSON.parse(JSON.stringify(triggerManualJob));
            triggerJobWithConfirmationMessage.status.action.confirmationMessage =
              confirmationMessage;
            createWrapper({
              props: {
                job: triggerJobWithConfirmationMessage,
              },
            });
            await findActionComponent().trigger('click');
          });

          it(`${visibilityText} the modal`, () => {
            expect(findModal().exists()).toBe(exists);
          });
        },
      );

      it('displays quotes in custom message correctly', async () => {
        const triggerJobWithConfirmationMessage = JSON.parse(JSON.stringify(triggerManualJob));
        triggerJobWithConfirmationMessage.status.action.confirmationMessage =
          "This is a custom message with 'quotes'.";
        createWrapper({
          props: {
            job: triggerJobWithConfirmationMessage,
          },
        });
        await findActionComponent().trigger('click');

        expect(findModal().text()).toContain("This is a custom message with 'quotes'.");
        expect(findModal().text()).not.toContain('&#39;');
      });
    });

    describe('when showing the modal', () => {
      it.each`
        buttonName   | shouldTriggerActionClick | actionBtn
        ${'primary'} | ${true}                  | ${clickOnModalPrimaryBtn}
        ${'cancel'}  | ${false}                 | ${clickOnModalCancelBtn}
        ${'close'}   | ${false}                 | ${clickOnModalCloseBtn}
      `(
        'clicking on $buttonName will pass down shouldTriggerActionClick as $shouldTriggerActionClick to the action component',
        async ({ shouldTriggerActionClick, actionBtn }) => {
          createWrapper({
            props: {
              skipRetryModal: false,
              job: triggerJobWithRetryAction,
            },
          });
          await findActionComponent().trigger('click');

          await actionBtn();

          expect(findActionComponent().props().shouldTriggerClick).toBe(shouldTriggerActionClick);
        },
      );

      describe('when job is manual and manual confirmation message is presented', () => {
        let triggerJobWithConfirmationMessage;
        let confirmationMessage;
        let modal;

        beforeEach(async () => {
          triggerJobWithConfirmationMessage = {
            ...triggerManualJob,
          };
          confirmationMessage = 'Are you sure you want to run this job?';
          triggerJobWithConfirmationMessage.status.action.confirmationMessage = confirmationMessage;

          createWrapper({
            props: {
              job: triggerJobWithConfirmationMessage,
            },
          });
          await findActionComponent().trigger('click');

          modal = findModal();
        });

        it('shows the manual confirmation message', () => {
          expect(modal.props().title).toBe(
            `Are you sure you want to run ${triggerJobWithConfirmationMessage.name}?`,
          );
          expect(modal.props().actionPrimary.text).toBe('Yes, run trigger');
          expect(modal.html()).toContain(confirmationMessage);
        });
      });
    });

    describe('when not checking the "do not show this again" checkbox', () => {
      it.each`
        actionName      | actionBtn
        ${'closing'}    | ${clickOnModalCloseBtn}
        ${'cancelling'} | ${clickOnModalCancelBtn}
        ${'confirming'} | ${clickOnModalPrimaryBtn}
      `(
        'does not emit any event and will not modify localstorage on $actionName',
        async ({ actionBtn }) => {
          createWrapper({
            props: {
              skipRetryModal: false,
              job: triggerJobWithRetryAction,
            },
          });
          await findActionComponent().trigger('click');
          await actionBtn();

          expect(wrapper.emitted('set-skip-retry-modal')).toBeUndefined();
          expect(localStorage.setItem).not.toHaveBeenCalled();
        },
      );
    });

    describe('when checking the "do not show this again" checkbox', () => {
      it.each`
        actionName      | actionBtn
        ${'closing'}    | ${clickOnModalCloseBtn}
        ${'cancelling'} | ${clickOnModalCancelBtn}
        ${'confirming'} | ${clickOnModalPrimaryBtn}
      `(
        'emits "set-skip-retry-modal" and set local storage key on $actionName the modal',
        async ({ actionBtn }) => {
          // We are passing the checkbox as a slot to the GlModal.
          // The way GlModal is mounted, we can neither click on the box
          // or emit an event directly. We therefore set the data property
          // as it would be if the box was checked.
          createWrapper({
            data() {
              return {
                currentSkipModalValue: true,
              };
            },
            props: {
              skipRetryModal: false,
              job: triggerJobWithRetryAction,
            },
          });
          await findActionComponent().trigger('click');
          await actionBtn();

          expect(wrapper.emitted('set-skip-retry-modal')).toHaveLength(1);
          expect(localStorage.setItem).toHaveBeenCalledWith('skip_retry_modal', 'true');
        },
      );
    });
  });
});
