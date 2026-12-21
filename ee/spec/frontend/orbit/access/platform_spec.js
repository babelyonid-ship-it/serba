import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { parseOrbitPlatform } from 'ee/orbit/access/platform';

jest.mock('~/sentry/sentry_browser_wrapper');

describe('parseOrbitPlatform', () => {
  describe.each([undefined, ''])('when the attribute is %p', (json) => {
    let platform;

    beforeEach(() => {
      platform = parseOrbitPlatform(json);
    });

    it('defaults to GitLab.com', () => {
      expect(platform).toEqual({ saas: true, instance: null });
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });

  it('parses the platform and its instance', () => {
    const json = JSON.stringify({ saas: false, instance: { state: 'TRIAL_ELIGIBLE' } });

    expect(parseOrbitPlatform(json)).toEqual({
      saas: false,
      instance: { state: 'TRIAL_ELIGIBLE' },
    });
  });

  describe('when the attribute omits the instance', () => {
    let platform;

    beforeEach(() => {
      platform = parseOrbitPlatform(JSON.stringify({ saas: false }));
    });

    it('keeps the instance null', () => {
      expect(platform).toEqual({
        saas: false,
        instance: null,
      });
    });
  });

  describe.each(['not json', 'null'])('when the attribute is %p', (json) => {
    let platform;

    beforeEach(() => {
      platform = parseOrbitPlatform(json);
    });

    it('defaults and reports to Sentry', () => {
      expect(platform).toEqual({ saas: true, instance: null });
      expect(Sentry.captureException).toHaveBeenCalledTimes(1);
    });
  });

  describe('when saas is not a boolean', () => {
    let platform;

    beforeEach(() => {
      const json = JSON.stringify({ saas: 'yes', instance: { state: 'UNLICENSED' } });

      platform = parseOrbitPlatform(json);
    });

    it('falls back to GitLab.com', () => {
      expect(platform).toEqual({ saas: true, instance: { state: 'UNLICENSED' } });
      expect(Sentry.captureException).not.toHaveBeenCalled();
    });
  });
});
