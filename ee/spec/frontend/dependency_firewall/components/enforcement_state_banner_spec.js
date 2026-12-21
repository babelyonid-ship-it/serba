import { GlAlert, GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useFakeDate } from 'helpers/fake_date';
import { localeDateFormat } from '~/lib/utils/datetime_utility';
import EnforcementStateBanner from 'ee/dependency_firewall/components/enforcement_state_banner.vue';

const SETTINGS_PATH = '/groups/gitlab-org/-/settings/secure#js-dependency-firewall-settings';
const CHANGED_BY = { id: 'gid://gitlab/User/1', name: 'Jane Doe', webPath: '/jdoe' };
const ROOT_GROUP_NAME = 'Gitlab Org';
const STILL_CHECKED =
  "Packages aren't blocked. Dependency Firewall still checks them and counts what it would have blocked.";

describe('EnforcementStateBanner', () => {
  useFakeDate(2020, 6, 10);

  let wrapper;

  const since = () => new Date().toISOString();
  const formattedSince = () => localeDateFormat.asDate.format(new Date());

  const findAlert = () => wrapper.findComponent(GlAlert);
  const findUserLink = () => wrapper.findComponent(GlLink);

  const createComponent = ({
    enforcementStatus,
    enforcementSettingsPath = SETTINGS_PATH,
    rootGroupName = ROOT_GROUP_NAME,
  } = {}) => {
    wrapper = shallowMountExtended(EnforcementStateBanner, {
      propsData: { enforcementStatus, enforcementSettingsPath, rootGroupName },
      stubs: { GlAlert, GlSprintf },
    });
  };

  const turnedOff = (overrides = {}) => ({
    state: 'MONITORING',
    reason: 'TOGGLE_OFF',
    since: since(),
    changedBy: CHANGED_BY,
    ...overrides,
  });

  describe('when a user turned enforcement off', () => {
    beforeEach(() => {
      createComponent({ enforcementStatus: turnedOff() });
    });

    it('renders a non-dismissible danger alert saying who turned enforcement off and on what date', () => {
      expect(findAlert().props()).toMatchObject({
        variant: 'danger',
        dismissible: false,
        title: "Dependency Firewall isn't enforcing your policies",
      });
      expect(findAlert().text()).toContain(
        `Jane Doe turned off enforcement in group settings on ${formattedSince()}.`,
      );
      expect(findAlert().text()).toContain(STILL_CHECKED);
    });

    it('links the name to the user who turned enforcement off', () => {
      expect(findUserLink().attributes('href')).toBe('/jdoe');
    });

    it('links the primary button to the enforcement settings', () => {
      expect(findAlert().props()).toMatchObject({
        primaryButtonText: 'Turn on enforcement',
        primaryButtonLink: SETTINGS_PATH,
      });
    });

    it('does not tell the user to ask an Owner', () => {
      expect(findAlert().text()).not.toContain('Only an Owner');
    });
  });

  describe('when the user who turned enforcement off is unknown', () => {
    beforeEach(() => {
      createComponent({ enforcementStatus: turnedOff({ changedBy: null }) });
    });

    it('says the date enforcement was turned off, without a user link', () => {
      expect(findAlert().text()).toContain(
        `Enforcement was turned off in group settings on ${formattedSince()}.`,
      );
      expect(findAlert().text()).not.toContain('turned off enforcement');
      expect(findUserLink().exists()).toBe(false);
    });
  });

  describe('when the monitoring reason and start are not recorded yet', () => {
    beforeEach(() => {
      createComponent({ enforcementStatus: turnedOff({ reason: null, since: null }) });
    });

    it('says enforcement is turned off, without a date', () => {
      expect(findAlert().text()).toContain('Enforcement is turned off in group settings.');
      expect(findAlert().text()).not.toContain('Enforcement was turned off');
      expect(findAlert().text()).toContain(STILL_CHECKED);
    });
  });

  describe('without an enforcement settings path', () => {
    beforeEach(() => {
      createComponent({ enforcementStatus: turnedOff(), enforcementSettingsPath: null });
    });

    it('renders no primary button', () => {
      expect(findAlert().props()).toMatchObject({
        primaryButtonText: null,
        primaryButtonLink: null,
      });
    });

    it.each`
      rootGroupName   | ownerLine
      ${'Gitlab Org'} | ${'Only an Owner can change this. Ask an Owner of Gitlab Org.'}
      ${null}         | ${'Only an Owner can change this. Ask an Owner of the top-level group.'}
      ${'<b>R&D</b>'} | ${'Only an Owner can change this. Ask an Owner of <b>R&D</b>.'}
    `('tells the user to ask an Owner of $rootGroupName', ({ rootGroupName, ownerLine }) => {
      createComponent({
        enforcementStatus: turnedOff(),
        enforcementSettingsPath: null,
        rootGroupName,
      });

      expect(findAlert().text()).toContain(ownerLine);
    });
  });

  describe.each`
    description                              | overrides
    ${'there is no enforcement status'}      | ${null}
    ${'the firewall is enforcing'}           | ${{ state: 'ENFORCING', reason: null }}
    ${'the beta trial ended'}                | ${{ reason: 'TRIAL_ENDED' }}
    ${'the group ran out of GitLab Credits'} | ${{ reason: 'CREDITS_EXHAUSTED' }}
  `('when $description', ({ overrides }) => {
    beforeEach(() => {
      createComponent({ enforcementStatus: overrides && turnedOff(overrides) });
    });

    it('renders no alert', () => {
      expect(findAlert().exists()).toBe(false);
    });
  });
});
