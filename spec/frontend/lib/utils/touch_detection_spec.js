import { hasTouchCapability } from '~/lib/utils/touch_detection';

describe('Touch Detection Utility', () => {
  let originalOntouchstart;
  let originalMaxTouchPoints;
  let originalMsMaxTouchPoints;
  let originalDocumentTouch;
  let originalDocumentProto;

  beforeEach(() => {
    originalDocumentProto = Object.getPrototypeOf(document);
    originalOntouchstart = window.ontouchstart;
    originalMaxTouchPoints = Object.getOwnPropertyDescriptor(navigator, 'maxTouchPoints');
    originalMsMaxTouchPoints = Object.getOwnPropertyDescriptor(navigator, 'msMaxTouchPoints');
    originalDocumentTouch = window.DocumentTouch;

    delete window.ontouchstart;
    delete window.DocumentTouch;
  });

  afterEach(() => {
    if (originalOntouchstart !== undefined) {
      window.ontouchstart = originalOntouchstart;
    } else {
      delete window.ontouchstart;
    }

    if (originalMaxTouchPoints) {
      Object.defineProperty(navigator, 'maxTouchPoints', originalMaxTouchPoints);
    } else {
      delete navigator.maxTouchPoints;
    }

    if (originalMsMaxTouchPoints) {
      Object.defineProperty(navigator, 'msMaxTouchPoints', originalMsMaxTouchPoints);
    } else {
      delete navigator.msMaxTouchPoints;
    }

    if (originalDocumentTouch) {
      window.DocumentTouch = originalDocumentTouch;
    }

    Object.setPrototypeOf(document, originalDocumentProto);
  });

  describe('hasTouchCapability', () => {
    describe('when ontouchstart is available', () => {
      beforeEach(() => {
        window.ontouchstart = null;
      });

      it('returns true', () => {
        expect(hasTouchCapability()).toBe(true);
      });
    });

    describe('when maxTouchPoints is greater than 0', () => {
      beforeEach(() => {
        Object.defineProperty(navigator, 'maxTouchPoints', {
          value: 1,
          configurable: true,
        });
      });

      it('returns true', () => {
        expect(hasTouchCapability()).toBe(true);
      });
    });

    describe('when msMaxTouchPoints is greater than 0', () => {
      beforeEach(() => {
        Object.defineProperty(navigator, 'maxTouchPoints', {
          value: 0,
          configurable: true,
        });
        Object.defineProperty(navigator, 'msMaxTouchPoints', {
          value: 1,
          configurable: true,
        });
      });

      it('returns true', () => {
        expect(hasTouchCapability()).toBe(true);
      });
    });

    describe('when no touch capability is detected', () => {
      beforeEach(() => {
        Object.defineProperty(navigator, 'maxTouchPoints', {
          value: 0,
          configurable: true,
        });
        Object.defineProperty(navigator, 'msMaxTouchPoints', {
          value: 0,
          configurable: true,
        });
      });

      it('returns false', () => {
        expect(hasTouchCapability()).toBe(false);
      });
    });

    describe('when DocumentTouch is available and document is instance of DocumentTouch', () => {
      beforeEach(() => {
        Object.defineProperty(navigator, 'maxTouchPoints', {
          value: 0,
          configurable: true,
        });
        Object.defineProperty(navigator, 'msMaxTouchPoints', {
          value: 0,
          configurable: true,
        });

        window.DocumentTouch = function DocumentTouch() {};
        Object.setPrototypeOf(document, window.DocumentTouch.prototype);
      });

      it('returns true', () => {
        expect(hasTouchCapability()).toBe(true);
      });
    });
  });
});
