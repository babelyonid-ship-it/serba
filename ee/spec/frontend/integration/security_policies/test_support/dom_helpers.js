// Copied from ee_jest/integration/helpers/test_helpers until the package ships them: https://gitlab.com/gitlab-org/frontend/toolkit/tests/-/work_items/28
import { waitFor, within } from '@testing-library/vue';

export const waitForElement = (finder) =>
  waitFor(() => {
    const element = finder();
    expect(element).not.toBe(null);
    return element;
  });

// Yields the element only once it accepts clicks: GlButton keeps it in the DOM but marks it
// `aria-disabled` while an update is in flight. Returning null keeps `waitForElement` polling.
export const whenEnabled = (finder) => () => {
  const element = finder();
  return element?.getAttribute('aria-disabled') === 'true' ? null : element;
};

// Same as VTU's `.text()`: collapses whitespace runs and trims.
export function getText(el) {
  return el.textContent.replace(/\s+/g, ' ').trim();
}

// Computes no styles, unlike a role query by accessible name.
export const findButtonContainingText = (text, container) =>
  within(container).queryByText(text)?.closest('button') ?? null;

export const findButtonByLabel = (label, container) =>
  within(container).queryByLabelText(label, { selector: 'button' });

function setInputValue(input, value, eventType = 'input') {
  // eslint-disable-next-line no-param-reassign
  input.value = value;
  input.dispatchEvent(new Event(eventType, { bubbles: true }));
}

export async function waitAndClick(finder) {
  const element = await waitForElement(finder);
  element.click();
  return element;
}

export async function waitAndSetValue(finder, value, eventType = 'input') {
  const element = await waitForElement(finder);
  setInputValue(element, value, eventType);
  return element;
}

export function waitForAssertion(assertion) {
  return waitFor(() => {
    assertion();
  });
}
