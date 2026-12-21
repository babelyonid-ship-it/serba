import FilteredSearchTokenKeys from '~/filtered_search/filtered_search_token_keys';

describe('Filtered Search Token Keys', () => {
  const tokenKeys = [
    {
      key: 'author',
      type: 'string',
      param: 'username',
      symbol: '@',
      icon: 'pencil',
      tag: '@author',
    },
  ];

  const conditions = [
    {
      url: 'assignee_id=0',
      tokenKey: 'assignee',
      value: 'none',
    },
  ];

  describe('get', () => {
    it('should return tokenKeys', () => {
      expect(new FilteredSearchTokenKeys().get()).not.toBeNull();
    });

    it('should return tokenKeys as an array', () => {
      expect(new FilteredSearchTokenKeys().get() instanceof Array).toBe(true);
    });
  });

  describe('getKeys', () => {
    it('should return keys', () => {
      const getKeys = new FilteredSearchTokenKeys(tokenKeys).getKeys();
      const keys = new FilteredSearchTokenKeys(tokenKeys).get().map((i) => i.key);

      keys.forEach((key, i) => {
        expect(key).toEqual(getKeys[i]);
      });
    });
  });

  describe('getConditions', () => {
    it('should return conditions', () => {
      expect(new FilteredSearchTokenKeys().getConditions()).not.toBeNull();
    });

    it('should return conditions as an array', () => {
      expect(new FilteredSearchTokenKeys().getConditions() instanceof Array).toBe(true);
    });
  });

  describe('searchByKey', () => {
    describe('when key not found', () => {
      let tokenKey;

      beforeEach(() => {
        tokenKey = new FilteredSearchTokenKeys(tokenKeys).searchByKey('notakey');
      });

      it('should return null', () => {
        expect(tokenKey).toBeNull();
      });
    });

    describe('when found by key', () => {
      let result;

      beforeEach(() => {
        result = new FilteredSearchTokenKeys(tokenKeys).searchByKey(tokenKeys[0].key);
      });

      it('should return tokenKey', () => {
        expect(result).toEqual(tokenKeys[0]);
      });
    });
  });

  describe('searchBySymbol', () => {
    describe('when symbol not found', () => {
      let tokenKey;

      beforeEach(() => {
        tokenKey = new FilteredSearchTokenKeys(tokenKeys).searchBySymbol('notasymbol');
      });

      it('should return null', () => {
        expect(tokenKey).toBeNull();
      });
    });

    describe('when found by symbol', () => {
      let result;

      beforeEach(() => {
        result = new FilteredSearchTokenKeys(tokenKeys).searchBySymbol(tokenKeys[0].symbol);
      });

      it('should return tokenKey', () => {
        expect(result).toEqual(tokenKeys[0]);
      });
    });
  });

  describe('searchByKeyParam', () => {
    describe('when key param not found', () => {
      let tokenKey;

      beforeEach(() => {
        tokenKey = new FilteredSearchTokenKeys(tokenKeys).searchByKeyParam('notakeyparam');
      });

      it('should return null', () => {
        expect(tokenKey).toBeNull();
      });
    });

    describe('when found by key param', () => {
      let result;

      beforeEach(() => {
        result = new FilteredSearchTokenKeys(tokenKeys).searchByKeyParam(
          `${tokenKeys[0].key}_${tokenKeys[0].param}`,
        );
      });

      it('should return tokenKey', () => {
        expect(result).toEqual(tokenKeys[0]);
      });
    });

    it('should return alternative tokenKey for a key param', () => {
      const result = new FilteredSearchTokenKeys(tokenKeys).searchByKeyParam(
        `${tokenKeys[0].key}_${tokenKeys[0].param}`,
      );

      expect(result).toEqual(tokenKeys[0]);
    });
  });

  describe('searchByConditionUrl', () => {
    describe('when condition url not found', () => {
      let condition;

      beforeEach(() => {
        condition = new FilteredSearchTokenKeys([], [], conditions).searchByConditionUrl(null);
      });

      it('should return null', () => {
        expect(condition).toBeNull();
      });
    });

    describe('when found by url', () => {
      let result;

      beforeEach(() => {
        result = new FilteredSearchTokenKeys([], [], conditions).searchByConditionUrl(
          conditions[0].url,
        );
      });

      it('should return condition', () => {
        expect(result).toBe(conditions[0]);
      });
    });
  });

  describe('searchByConditionKeyValue', () => {
    describe('when condition tokenKey and value not found', () => {
      let condition;

      beforeEach(() => {
        condition = new FilteredSearchTokenKeys([], [], conditions).searchByConditionKeyValue(
          null,
          null,
          null,
        );
      });

      it('should return null', () => {
        expect(condition).toBeNull();
      });
    });

    describe('when found by tokenKey and value', () => {
      let result;

      beforeEach(() => {
        result = new FilteredSearchTokenKeys([], [], conditions).searchByConditionKeyValue(
          conditions[0].tokenKey,
          conditions[0].operator,
          conditions[0].value,
        );
      });

      it('should return condition', () => {
        expect(result).toEqual(conditions[0]);
      });
    });
  });
});
