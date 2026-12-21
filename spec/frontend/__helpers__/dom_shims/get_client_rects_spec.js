const createTestElement = () => {
  const element = document.createElement('div');

  element.textContent = 'Hello World!';

  return element;
};

describe('DOM patch for getClientRects', () => {
  let origHtml;
  let el;

  beforeEach(() => {
    origHtml = document.body.innerHTML;
    el = createTestElement();
  });

  afterEach(() => {
    document.body.innerHTML = origHtml;
  });

  describe('toBeVisible matcher', () => {
    it('does not match a detached element', () => {
      expect(el).not.toBeVisible();
    });

    describe('when attached to document', () => {
      beforeEach(() => {
        document.body.appendChild(el);
      });

      it('matches', () => {
        expect(el).toBeVisible();
      });
    });

    describe('with parent and attached to document', () => {
      let parentEl;

      beforeEach(() => {
        parentEl = createTestElement();
        parentEl.appendChild(el);
        document.body.appendChild(parentEl);
      });

      it('matches', () => {
        expect(el).toBeVisible();
      });

      describe.each`
        style
        ${{ display: 'none' }}
        ${{ visibility: 'hidden' }}
      `('with style $style', ({ style }) => {
        describe('when applied to element', () => {
          beforeEach(() => {
            Object.assign(el.style, style);
          });

          it('does not match', () => {
            expect(el).not.toBeVisible();
          });
        });

        describe('when applied to parent', () => {
          beforeEach(() => {
            Object.assign(parentEl.style, style);
          });

          it('does not match', () => {
            expect(el).not.toBeVisible();
          });
        });
      });
    });
  });
});
