import {
  PROJECT_DROPDOWN_I18N,
  createDebouncedSearch,
  normalizeSearchTerm,
  projectsToListboxItems,
  getDropdownCategory,
  getDropdownVariant,
  getProjectsText,
  filterExistingSelectedIds,
  withUnresolvedSelections,
  hydrateInBatches,
} from 'ee/security_orchestration/components/shared/project_dropdown_utils';

describe('project_dropdown_utils', () => {
  describe('PROJECT_DROPDOWN_I18N', () => {
    it('has the correct header text', () => {
      expect(PROJECT_DROPDOWN_I18N.projectDropdownHeader).toBe('Select projects');
    });
  });

  describe('createDebouncedSearch', () => {
    it('creates a debounced function', () => {
      const mockFn = jest.fn();
      const debouncedFn = createDebouncedSearch(mockFn);

      expect(typeof debouncedFn).toBe('function');
      expect(typeof debouncedFn.cancel).toBe('function');
    });
  });

  describe('normalizeSearchTerm', () => {
    it('trims whitespace', () => {
      expect(normalizeSearchTerm('  test  ')).toBe('test');
    });

    it('handles empty string', () => {
      expect(normalizeSearchTerm('')).toBe('');
    });

    it('handles undefined', () => {
      expect(normalizeSearchTerm()).toBe('');
    });
  });

  describe('projectsToListboxItems', () => {
    const mockProjects = [
      { id: '1', name: 'Project 1', fullPath: 'group/project-1' },
      { id: '2', name: 'Project 2', fullPath: 'group/project-2' },
    ];

    it('transforms projects to listbox items', () => {
      const result = projectsToListboxItems(mockProjects);

      expect(result).toEqual([
        { value: '1', text: 'Project 1', fullPath: 'group/project-1' },
        { value: '2', text: 'Project 2', fullPath: 'group/project-2' },
      ]);
    });

    it('filters items by search term in name', () => {
      const result = projectsToListboxItems(mockProjects, 'Project 1');

      expect(result).toHaveLength(1);
      expect(result[0].value).toBe('1');
    });

    it('filters items by search term in fullPath', () => {
      const result = projectsToListboxItems(mockProjects, 'project-2');

      expect(result).toHaveLength(1);
      expect(result[0].value).toBe('2');
    });
  });

  describe('getDropdownCategory', () => {
    describe('when state is true', () => {
      it('returns primary', () => {
        expect(getDropdownCategory(true)).toBe('primary');
      });
    });

    describe('when state is false', () => {
      it('returns secondary', () => {
        expect(getDropdownCategory(false)).toBe('secondary');
      });
    });
  });

  describe('getDropdownVariant', () => {
    describe('when state is true', () => {
      it('returns default', () => {
        expect(getDropdownVariant(true)).toBe('default');
      });
    });

    describe('when state is false', () => {
      it('returns danger', () => {
        expect(getDropdownVariant(false)).toBe('danger');
      });
    });
  });

  describe('getProjectsText', () => {
    it('returns singular form for 1', () => {
      expect(getProjectsText(1)).toBe('project');
    });

    it('returns plural form for multiple', () => {
      expect(getProjectsText(5)).toBe('projects');
    });

    it('returns plural form for 0', () => {
      expect(getProjectsText(0)).toBe('projects');
    });
  });

  describe('filterExistingSelectedIds', () => {
    const projectIds = ['1', '2', '3'];

    it('filters to only include existing ids', () => {
      const selectedIds = ['1', '4', '2'];

      expect(filterExistingSelectedIds(selectedIds, projectIds)).toEqual(['1', '2']);
    });

    describe('when no matches', () => {
      let selectedIds;

      beforeEach(() => {
        selectedIds = ['4', '5'];
      });

      it('returns empty array', () => {
        expect(filterExistingSelectedIds(selectedIds, projectIds)).toEqual([]);
      });
    });

    describe('when all match', () => {
      let selectedIds;

      beforeEach(() => {
        selectedIds = ['1', '2'];
      });

      it('returns all', () => {
        expect(filterExistingSelectedIds(selectedIds, projectIds)).toEqual(['1', '2']);
      });
    });
  });

  describe('withUnresolvedSelections', () => {
    const selectedItems = [{ id: '1', name: 'Project 1' }];

    it('appends an id-only entry for every unresolved selection', () => {
      expect(withUnresolvedSelections(selectedItems, ['4', '5'])).toEqual([
        ...selectedItems,
        { id: '4' },
        { id: '5' },
      ]);
    });

    it('keeps the full project for a retained id that is loaded but filtered out', () => {
      const hidden = { id: '4', name: 'Project 4' };

      expect(
        withUnresolvedSelections(selectedItems, ['4', '5'], [...selectedItems, hidden]),
      ).toEqual([...selectedItems, hidden, { id: '5' }]);
    });

    describe('when everything resolved', () => {
      it('returns the selected items unchanged', () => {
        expect(withUnresolvedSelections(selectedItems, [])).toEqual(selectedItems);
      });
    });
  });

  describe('hydrateInBatches', () => {
    const ids = Array.from({ length: 150 }, (_, index) => `${index}`);
    const toProjects = (batch) => batch.map((id) => ({ id }));

    it('fetches the ids in batches of 100', async () => {
      const fetchBatch = jest.fn((batch) => Promise.resolve(toProjects(batch)));

      const result = await hydrateInBatches(ids, fetchBatch);

      expect(fetchBatch.mock.calls.map(([batch]) => batch)).toEqual([
        ids.slice(0, 100),
        ids.slice(100),
      ]);
      expect(result).toEqual({ projects: toProjects(ids), failed: false });
    });

    describe('when one fails', () => {
      let fetchBatch;

      beforeEach(() => {
        fetchBatch = jest
          .fn()
          .mockResolvedValueOnce(toProjects(ids.slice(0, 100)))
          .mockRejectedValueOnce(new Error());
      });

      it('keeps the projects of the batches that resolved', async () => {
        expect(await hydrateInBatches(ids, fetchBatch)).toEqual({
          projects: toProjects(ids.slice(0, 100)),
          failed: true,
        });
      });
    });

    it('makes no request without ids', async () => {
      const fetchBatch = jest.fn();

      expect(await hydrateInBatches([], fetchBatch)).toEqual({ projects: [], failed: false });
      expect(fetchBatch).not.toHaveBeenCalled();
    });
  });
});
