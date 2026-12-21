import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  getText,
  screen,
  waitAndClick,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import trial from './fixture_variants/trial';
import { mountArtifactRegistrySettings } from './test_setup';

const findStartButton = () => screen.queryByTestId('start-trial');
const findOffer = () => screen.queryByTestId('trial-offer');

describe('Artifact Central trial in organization settings', () => {
  describe('when the user can start the trial on GitLab.com', () => {
    beforeEach(async () => {
      window.gon.dot_com = true;
      mountArtifactRegistrySettings();
      await waitForElement(findOffer);
    });

    it('offers the trial with its credits', () => {
      expect(getText(findOffer())).toContain(
        'Start a 30-day trial with 300 free GitLab Credits, whichever runs out first.',
      );
      expect(findStartButton()).not.toBeNull();
    });

    describe('when the user starts the trial', () => {
      beforeEach(async () => {
        await waitAndClick(findStartButton);
        await waitForElement(() => screen.queryByTestId('trial-active'));
      });

      it('shows the active trial and no start button', () => {
        expect(getText(screen.queryByTestId('trial-active'))).toContain(
          'Your trial is active until',
        );
        expect(findStartButton()).toBeNull();
      });
    });
  });

  describe('when only an instance administrator can start the trial', () => {
    beforeEach(async () => {
      window.gon.dot_com = false;
      setQueryVariant(trial).cannotStart();
      mountArtifactRegistrySettings();
      await waitForElement(() => screen.queryByTestId('trial-ask-admin'));
    });

    it('asks for an administrator and offers no start button', () => {
      expect(getText(screen.queryByTestId('trial-ask-admin'))).toBe(
        'Only an instance administrator can start the trial.',
      );
      expect(findStartButton()).toBeNull();
      expect(findOffer()).toBeNull();
    });
  });
});
