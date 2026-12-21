import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { initStandardReviewToggle } from 'ee/duo_code_review/init_standard_review_toggle';

describe('initStandardReviewToggle', () => {
  const findCheckbox = () => document.querySelector('.js-duo-code-review-standard-allowed');
  const findLite = () => document.querySelector('.js-duo-code-review-lite-level');
  const findStandard = () => document.querySelector('.js-duo-code-review-standard-level');

  const setUpFixture = ({ allowed = true, level = 'standard' } = {}) => {
    setHTMLFixture(`
      <form>
        <input type="checkbox" class="js-duo-code-review-standard-allowed" ${allowed ? 'checked' : ''} />
        <input type="radio" name="level" value="lite" class="js-duo-code-review-lite-level"
          ${level === 'lite' ? 'checked' : ''} />
        <input type="radio" name="level" value="standard" class="js-duo-code-review-standard-level"
          ${level === 'standard' ? 'checked' : ''} />
      </form>
    `);
  };

  const setAllowed = (checked) => {
    findCheckbox().checked = checked;
    findCheckbox().dispatchEvent(new Event('change'));
  };

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('when Standard reviews are allowed', () => {
    beforeEach(() => {
      setUpFixture();
      initStandardReviewToggle();
    });

    it('keeps the level options enabled', () => {
      expect(findLite().disabled).toBe(false);
      expect(findStandard().disabled).toBe(false);
      expect(findStandard().checked).toBe(true);
    });
  });

  describe('when Standard reviews are not allowed', () => {
    beforeEach(() => {
      setUpFixture({ allowed: false });
      initStandardReviewToggle();
    });

    it('disables the level options on load, without changing the value', () => {
      expect(findLite().disabled).toBe(true);
      expect(findStandard().disabled).toBe(true);
      expect(findStandard().checked).toBe(true);
    });
  });

  it('does not submit the level while Standard reviews are not allowed', () => {
    setUpFixture({ allowed: false });
    initStandardReviewToggle();

    expect(new FormData(document.querySelector('form')).has('level')).toBe(false);
  });

  describe('when the checkbox is cleared', () => {
    beforeEach(() => {
      setUpFixture();
      initStandardReviewToggle();
      setAllowed(false);
    });

    it('disables the level options', () => {
      expect(findLite().disabled).toBe(true);
      expect(findStandard().disabled).toBe(true);
    });
  });

  describe('when the checkbox is selected', () => {
    beforeEach(() => {
      setUpFixture({ allowed: false, level: 'lite' });
      initStandardReviewToggle();
      setAllowed(true);
    });

    it('enables the level options without changing the value', () => {
      expect(findLite().disabled).toBe(false);
      expect(findStandard().disabled).toBe(false);
      expect(findLite().checked).toBe(true);
    });
  });

  describe('when the settings are not on the page', () => {
    beforeEach(() => {
      setHTMLFixture('<form></form>');
    });

    it('does nothing', () => {
      expect(() => initStandardReviewToggle()).not.toThrow();
    });
  });
});
