import { screen } from '@testing-library/dom';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import waitForPromises from 'helpers/wait_for_promises';
import { initJiraConnect } from '~/jira_connect/subscriptions';
import { getJwt, setContextJwt } from '~/jira_connect/subscriptions/utils';
import AccessorUtilities from '~/lib/utils/accessor';

describe('initJiraConnect', () => {
  const mountApp = ({ contextJwt } = {}) => {
    const contextJwtAttribute = contextJwt ? `data-context-jwt="${contextJwt}"` : '';

    setHTMLFixture(
      `<div class="js-jira-connect-app" data-subscriptions="[]" data-public-key-storage-enabled="true" ${contextJwtAttribute}></div>`,
    );

    initJiraConnect();

    return waitForPromises();
  };

  const findHeading = (name) => screen.queryByRole('heading', { name });

  beforeEach(() => {
    global.AP = undefined;
    jest.spyOn(AccessorUtilities, 'canUseCrypto').mockReturnValue(true);
    window.gon = { gitlab_url: 'https://gitlab.example.com' };
  });

  afterEach(() => {
    setContextJwt(undefined);
    resetHTMLFixture();
  });

  describe('with a context token from the page', () => {
    beforeEach(() => mountApp({ contextJwt: 'page-jwt' }));

    it('keeps the token for API calls after the mount replaced the element', async () => {
      expect(document.querySelector('[data-context-jwt]')).toBe(null);
      expect(await getJwt()).toBe('page-jwt');
    });

    it('shows the sign-in page without the GitLab version form', () => {
      expect(findHeading('GitLab for Jira Configuration')).not.toBe(null);
    });
  });

  describe('without a context token', () => {
    beforeEach(() => mountApp());

    it('shows the sign-in page with the GitLab version form', () => {
      expect(findHeading('Welcome to GitLab for Jira')).not.toBe(null);
    });

    it('has no token of its own', async () => {
      expect(await getJwt()).toBeUndefined();
    });
  });

  describe('when the Atlassian script is not loaded', () => {
    beforeEach(() => {
      delete global.AP;
      return mountApp({ contextJwt: 'page-jwt' });
    });

    it('mounts the app', () => {
      expect(findHeading('GitLab for Jira Configuration')).not.toBe(null);
    });
  });
});
