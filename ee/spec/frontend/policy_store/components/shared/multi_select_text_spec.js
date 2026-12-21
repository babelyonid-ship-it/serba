import {
  renderMultiselectLabel,
  renderMultiSelectText,
} from 'ee/policy_store/components/shared/multi_select_text';

describe('renderMultiselectLabel', () => {
  it.each`
    useSingleOption | commonItems                             | items                                                                      | expectedText
    ${false}        | ${[]}                                   | ${{}}                                                                      | ${''}
    ${false}        | ${[]}                                   | ${{ project1: 'project 1', project2: 'project 2' }}                        | ${''}
    ${false}        | ${['project1', 'project2']}             | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1, project 2'}
    ${false}        | ${['project1', 'project2', 'project3']} | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1, project 2 +1 more'}
    ${true}         | ${['project1', 'project2', 'project3']} | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1 +2 more'}
    ${true}         | ${['project1', 'project2']}             | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1 +1 more'}
    ${true}         | ${[]}                                   | ${{}}                                                                      | ${''}
    ${true}         | ${['project1']}                         | ${{}}                                                                      | ${''}
  `('renders correct multiple label', ({ useSingleOption, commonItems, items, expectedText }) => {
    expect(renderMultiselectLabel({ useSingleOption, commonItems, items })).toBe(expectedText);
  });
});

describe('renderMultiSelectText', () => {
  it.each`
    selected                                | useAllSelected | useSingleOption | items                                                                      | expectedText
    ${[]}                                   | ${true}        | ${false}        | ${{}}                                                                      | ${'Select projects'}
    ${['project1']}                         | ${true}        | ${false}        | ${{ project1: 'project 1', project2: 'project 2' }}                        | ${'project 1'}
    ${['project1', 'project2']}             | ${true}        | ${false}        | ${{ project1: 'project 1', project2: 'project 2' }}                        | ${'All projects'}
    ${['project1', 'project2']}             | ${false}       | ${false}        | ${{ project1: 'project 1', project2: 'project 2' }}                        | ${'project 1, project 2'}
    ${['project1', 'project2', 'project3']} | ${false}       | ${false}        | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1, project 2 +1 more'}
    ${['project1']}                         | ${false}       | ${false}        | ${{ project1: 'project 1' }}                                               | ${'project 1'}
    ${['project1', 'project2']}             | ${true}        | ${false}        | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1, project 2'}
    ${[]}                                   | ${true}        | ${false}        | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'Select projects'}
    ${['project4', 'project5']}             | ${true}        | ${false}        | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'Select projects'}
    ${['project4', 'project5']}             | ${true}        | ${false}        | ${{ project2: 'project 2', project3: 'project 3' }}                        | ${'Select projects'}
    ${['project1', 'project2', 'project3']} | ${false}       | ${true}         | ${{ project1: 'project 1', project2: 'project 2', project3: 'project 3' }} | ${'project 1 +2 more'}
  `(
    'should render correct selection text',
    ({ selected, useAllSelected, useSingleOption, items, expectedText }) => {
      expect(
        renderMultiSelectText({
          selected,
          items,
          itemTypeName: 'projects',
          useAllSelected,
          useSingleOption,
        }),
      ).toBe(expectedText);
    },
  );
});
