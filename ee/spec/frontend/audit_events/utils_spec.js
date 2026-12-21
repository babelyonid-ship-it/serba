import {
  getTypeFromEntityType,
  getEntityTypeFromType,
  parseAuditEventSearchQuery,
  createAuditEventSearchQuery,
  mapAllMutationErrors,
  mapItemHeadersToFormData,
  getFormattedFormItem,
} from 'ee/audit_events/utils';
import { destinationDeleteMutationPopulator, mockExternalDestinationHeader } from './mock_data';
import { mockHttpTypeDestination } from './mock_data/consolidated_api';

describe('Audit Event Utils', () => {
  describe('getTypeFromEntityType', () => {
    describe('when given a valid entity type', () => {
      it('returns the correct type', () => {
        expect(getTypeFromEntityType('User')).toEqual('user');
      });
    });

    describe('when given an invalid entity type', () => {
      it('returns `undefined`', () => {
        expect(getTypeFromEntityType('ABCDEF')).toBeUndefined();
      });
    });
  });

  describe('getEntityTypeFromType', () => {
    describe('when given a valid type', () => {
      it('returns the correct entity type', () => {
        expect(getEntityTypeFromType('member')).toEqual('Author');
      });
    });

    describe('when given an invalid type', () => {
      it('returns `undefined`', () => {
        expect(getEntityTypeFromType('abcdef')).toBeUndefined();
      });
    });
  });

  describe('parseAuditEventSearchQuery', () => {
    it('returns a query object with parsed date values', () => {
      const input = {
        created_after: '2020-03-13',
        created_before: '2020-04-13',
        sortBy: 'created_asc',
      };

      expect(parseAuditEventSearchQuery(input)).toMatchObject({
        created_after: new Date('2020-03-13'),
        created_before: new Date('2020-04-13'),
        sortBy: 'created_asc',
      });
    });
  });

  describe('createAuditEventSearchQuery', () => {
    const createFilterParams = (type, data) => ({
      filterValue: [{ type, value: { data, operator: '=' } }],
      startDate: new Date('2020-03-13'),
      endDate: new Date('2020-04-13'),
      sortBy: 'bar',
    });

    it.each`
      type         | entity_type  | data       | entity_id | entity_username | author_username
      ${'user'}    | ${'User'}    | ${'@root'} | ${null}   | ${'root'}       | ${null}
      ${'member'}  | ${'Author'}  | ${'@root'} | ${null}   | ${null}         | ${'root'}
      ${'project'} | ${'Project'} | ${'1'}     | ${'1'}    | ${null}         | ${null}
      ${'group'}   | ${'Group'}   | ${'1'}     | ${'1'}    | ${null}         | ${null}
    `(
      'returns a query object with remapped keys and stringified dates for type $type',
      ({ type, entity_type, data, entity_id, entity_username, author_username }) => {
        const input = createFilterParams(type, data);

        expect(createAuditEventSearchQuery(input)).toEqual({
          entity_id,
          entity_username,
          author_username,
          entity_type,
          created_after: '2020-03-13',
          created_before: '2020-04-13',
          sort: 'bar',
          page: null,
        });
      },
    );
  });

  describe('mapItemHeadersToFormData', () => {
    const header1 = mockExternalDestinationHeader();
    const header2 = mockExternalDestinationHeader();
    const header3 = mockExternalDestinationHeader();

    describe.each([{}, { headers: {} }, { headers: { nodes: [] } }])(
      'when there are no headers',
      (item) => {
        it('returns an empty array', () => {
          expect(mapItemHeadersToFormData(item)).toEqual([]);
        });
      },
    );

    it('returns the formatted headers', () => {
      expect(mapItemHeadersToFormData({ headers: { nodes: [header1, header2] } })).toStrictEqual([
        {
          id: header1.id,
          name: header1.key,
          value: header1.value,
          active: false,
          validationErrors: { name: '' },
        },
        {
          id: header2.id,
          name: header2.key,
          value: header2.value,
          active: false,
          validationErrors: { name: '' },
        },
      ]);
    });

    describe('when headers are given', () => {
      it('applies the settings to each header', () => {
        expect(mapItemHeadersToFormData({ headers: { nodes: [header1, header2] } })).toStrictEqual([
          {
            id: header1.id,
            name: header1.key,
            value: header1.value,
            active: false,
            validationErrors: { name: '' },
          },
          {
            id: header2.id,
            name: header2.key,
            value: header2.value,
            active: false,
            validationErrors: { name: '' },
          },
        ]);
      });
    });

    it('sorts the headers by their ID', () => {
      expect(
        mapItemHeadersToFormData({ headers: { nodes: [header3, header1, header2] } }),
      ).toStrictEqual([
        {
          id: header1.id,
          name: header1.key,
          value: header1.value,
          active: false,
          validationErrors: { name: '' },
        },
        {
          id: header2.id,
          name: header2.key,
          value: header2.value,
          active: false,
          validationErrors: { name: '' },
        },
        {
          id: header3.id,
          name: header3.key,
          value: header3.value,
          active: false,
          validationErrors: { name: '' },
        },
      ]);
    });

    describe('when response is from the consolidated api', () => {
      it('returns headers', () => {
        expect(mapItemHeadersToFormData(mockHttpTypeDestination[0])).toStrictEqual([
          {
            id: null,
            name: 'key1',
            value: 'test',
            active: true,
            validationErrors: { name: '' },
          },
        ]);
      });
    });
  });

  describe('mapAllMutationErrors', () => {
    describe('when there are no errors', () => {
      let mutations;

      beforeEach(() => {
        mutations = [
          Promise.resolve(destinationDeleteMutationPopulator()),
          Promise.resolve(destinationDeleteMutationPopulator()),
        ];
      });

      it('returns an empty array', async () => {
        await expect(
          mapAllMutationErrors(mutations, 'externalAuditEventDestinationDestroy'),
        ).resolves.toStrictEqual([]);
      });
    });

    it('throws any rejected errors', async () => {
      const error = new Error('rejected error');
      const mutations = [
        Promise.reject(error),
        Promise.resolve(destinationDeleteMutationPopulator()),
      ];

      await expect(
        mapAllMutationErrors(mutations, 'externalAuditEventDestinationDestroy'),
      ).rejects.toThrow(error);
    });

    it('returns the errors found within each mutations errors property', async () => {
      const errors = ['Validation error 1', 'Validation error 2', 'Validation error 3'];
      const mutations = [
        Promise.resolve(destinationDeleteMutationPopulator(errors)),
        Promise.resolve(destinationDeleteMutationPopulator()),
      ];

      await expect(
        mapAllMutationErrors(mutations, 'externalAuditEventDestinationDestroy'),
      ).resolves.toStrictEqual(errors);
    });
  });

  describe('getFormattedFormItem', () => {
    it('maps namespaceFilters to the array shape that the form components expect', () => {
      expect(getFormattedFormItem(mockHttpTypeDestination[0])).toEqual(
        expect.objectContaining({
          namespaceFilters: [
            {
              namespace: 'myGroup/project1',
              name: 'project1',
            },
          ],
        }),
      );
    });

    describe('when the item has no namespaceFilters', () => {
      let itemWithoutNamespaceFilters;

      beforeEach(() => {
        itemWithoutNamespaceFilters = { ...mockHttpTypeDestination[0], namespaceFilters: [] };
      });

      it('returns an empty namespaceFilters array', () => {
        expect(getFormattedFormItem(itemWithoutNamespaceFilters).namespaceFilters).toEqual([]);
      });
    });

    describe('when the item omits the field entirely', () => {
      it('returns an empty namespaceFilters array', () => {
        const { namespaceFilters: _omit, ...itemWithoutKey } = mockHttpTypeDestination[0];

        expect(getFormattedFormItem(itemWithoutKey).namespaceFilters).toEqual([]);
      });
    });
  });
});
