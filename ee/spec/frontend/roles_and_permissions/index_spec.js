import { initCustomRolesApp } from 'ee/roles_and_permissions';
import { unmountVueApp } from '~/lib/utils/vue3compat/init_vue_app';
import { resetHTMLFixture, setHTMLFixture } from 'helpers/fixtures';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';

jest.mock('~/lib/graphql', () => ({
  __esModule: true,
  ...jest.requireActual('~/lib/graphql'),
  default: () => jest.requireActual('helpers/mock_apollo_helper').default().defaultClient,
}));
jest.mock('ee/roles_and_permissions/components/role_tabs.vue', () => ({
  name: 'RoleTabs',
  render: () => null,
}));

describe('initCustomRolesApp', () => {
  const { bindInternalEventDocument } = useMockInternalEventsTracking();
  let app;

  beforeEach(() => {
    setHTMLFixture('<div id="js-roles-and-permissions" data-ldap-servers="null"></div>');
    app = initCustomRolesApp();
  });

  afterEach(() => {
    unmountVueApp(app);
    resetHTMLFixture();
  });

  it('tracks the page view once', () => {
    const { trackEventSpy } = bindInternalEventDocument();

    expect(trackEventSpy).toHaveBeenCalledTimes(1);
    expect(trackEventSpy).toHaveBeenCalledWith(
      'view_admin_application_settings_roles_and_permissions_pageload',
    );
  });
});
