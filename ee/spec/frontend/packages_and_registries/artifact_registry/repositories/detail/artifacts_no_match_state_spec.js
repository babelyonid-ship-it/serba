import { GlButton, GlEmptyState } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ArtifactsNoMatchState from 'ee/packages_and_registries/artifact_registry/repositories/detail/artifacts_no_match_state.vue';

describe('ArtifactRegistryArtifactsNoMatchState', () => {
  let wrapper;

  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findClearSearch = () => wrapper.findComponent(GlButton);

  beforeEach(() => {
    wrapper = mountExtended(ArtifactsNoMatchState);
  });

  it('says the search found nothing and how to recover', () => {
    expect(findEmptyState().props('title')).toBe('No results found');
    expect(findEmptyState().props('description')).toBe('Edit your search and try again.');
  });

  it('renders the search illustration rather than the empty-package one', () => {
    expect(findEmptyState().props('svgPath')).toContain('empty-search');
  });

  describe('the clear-search action', () => {
    it('is labelled for what it does', () => {
      expect(findClearSearch().text()).toBe('Clear search');
    });

    it('asks the page to clear the search on click', () => {
      findClearSearch().vm.$emit('click');

      expect(wrapper.emitted('clear-search')).toEqual([[]]);
    });
  });
});
