import { convertObjectPropsToCamelCase } from '~/lib/utils/common_utils';
import { getFirstComponentChild } from '~/lib/utils/vue3compat/get_first_component_child';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import handRaiseLeadEventHub from './event_hub';

export function initLazyHandRaiseLeadModal(el) {
  const { handRaiseLeadUser: user, handRaiseLeadSubmitPath: submitPath } = el.dataset;
  const isHandRaiseLeadAvailable = Boolean(user && submitPath);

  if (!isHandRaiseLeadAvailable || document.querySelector('.js-hand-raise-lead-modal')) {
    return isHandRaiseLeadAvailable;
  }

  let mountPromise = null;

  const handleOpenModal = (options) => {
    mountPromise =
      mountPromise ||
      Promise.all([
        import(
          /* webpackChunkName: 'handRaiseLeadModal' */
          'ee/hand_raise_leads/hand_raise_lead/components/hand_raise_lead_modal.vue'
        ),
        import(/* webpackChunkName: 'handRaiseLeadModal' */ 'ee/subscriptions/graphql/graphql'),
      ]).then(([{ default: HandRaiseLeadModal }, { default: apolloProvider }]) => {
        const modalEl = document.createElement('div');
        document.body.appendChild(modalEl);

        const app = initVueApp({
          el: modalEl,
          name: 'HandRaiseLeadModalRoot',
          apolloProvider,
          component: HandRaiseLeadModal,
          props: {
            user: convertObjectPropsToCamelCase(JSON.parse(user)),
            submitPath,
          },
        });

        // The mounted modal registers its own 'open-modal' listener, so stop
        // listening here to avoid handling later clicks twice.
        handRaiseLeadEventHub.$off('open-modal', handleOpenModal);

        return getFirstComponentChild(app);
      });

    mountPromise
      .then((modal) => modal.openModal(options))
      .catch((error) => Sentry.captureException(error));
  };

  handRaiseLeadEventHub.$on('open-modal', handleOpenModal);

  return isHandRaiseLeadAvailable;
}
