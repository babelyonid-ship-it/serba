import IssuableFilteredSearchTokenKeys, {
  createFilteredSearchTokenKeys,
} from '~/filtered_search/issuable_filtered_search_token_keys';

describe('Issues Filtered Search Token Keys', () => {
  describe('get', () => {
    let tokenKeys;

    beforeEach(() => {
      tokenKeys = IssuableFilteredSearchTokenKeys.get();
    });

    it('should return tokenKeys', () => {
      expect(tokenKeys).not.toBeNull();
    });

    it('should return tokenKeys as an array', () => {
      expect(tokenKeys instanceof Array).toBe(true);
    });

    it('should always return the same array', () => {
      const tokenKeys2 = IssuableFilteredSearchTokenKeys.get();

      expect(tokenKeys).toEqual(tokenKeys2);
    });

    it('should return assignee as a string', () => {
      const assignee = tokenKeys.find((tokenKey) => tokenKey.key === 'assignee');

      expect(assignee.type).toEqual('string');
    });
  });

  describe('getKeys', () => {
    it('should return keys', () => {
      const getKeys = IssuableFilteredSearchTokenKeys.getKeys();
      const keys = IssuableFilteredSearchTokenKeys.get().map((i) => i.key);

      keys.forEach((key, i) => {
        expect(key).toEqual(getKeys[i]);
      });
    });
  });

  describe('getConditions', () => {
    let conditions;

    beforeEach(() => {
      conditions = IssuableFilteredSearchTokenKeys.getConditions();
    });

    it('should return conditions', () => {
      expect(conditions).not.toBeNull();
    });

    it('should return conditions as an array', () => {
      expect(conditions instanceof Array).toBe(true);
    });
  });

  describe('searchByKey', () => {
    describe('when key not found', () => {
      let tokenKey;

      beforeEach(() => {
        tokenKey = IssuableFilteredSearchTokenKeys.searchByKey('notakey');
      });

      it('should return null', () => {
        expect(tokenKey).toBeNull();
      });
    });

    describe('when found by key', () => {
      let tokenKeys;
      let result;

      beforeEach(() => {
        tokenKeys = IssuableFilteredSearchTokenKeys.get();
        result = IssuableFilteredSearchTokenKeys.searchByKey(tokenKeys[0].key);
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
        tokenKey = IssuableFilteredSearchTokenKeys.searchBySymbol('notasymbol');
      });

      it('should return null', () => {
        expect(tokenKey).toBeNull();
      });
    });

    describe('when found by symbol', () => {
      let tokenKeys;
      let result;

      beforeEach(() => {
        tokenKeys = IssuableFilteredSearchTokenKeys.get();
        result = IssuableFilteredSearchTokenKeys.searchBySymbol(tokenKeys[0].symbol);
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
        tokenKey = IssuableFilteredSearchTokenKeys.searchByKeyParam('notakeyparam');
      });

      it('should return null', () => {
        expect(tokenKey).toBeNull();
      });
    });

    describe('when found by key param', () => {
      let tokenKeys;
      let result;

      beforeEach(() => {
        tokenKeys = IssuableFilteredSearchTokenKeys.get();
        result = IssuableFilteredSearchTokenKeys.searchByKeyParam(
          `${tokenKeys[0].key}_${tokenKeys[0].param}`,
        );
      });

      it('should return tokenKey', () => {
        expect(result).toEqual(tokenKeys[0]);
      });
    });

    it('should return alternative tokenKey for a key param', () => {
      const tokenKeys = IssuableFilteredSearchTokenKeys.getAlternatives();
      const result = IssuableFilteredSearchTokenKeys.searchByKeyParam(
        `${tokenKeys[0].key}_${tokenKeys[0].param}`,
      );

      expect(result).toEqual(tokenKeys[0]);
    });
  });

  describe('searchByConditionUrl', () => {
    describe('when condition url not found', () => {
      let condition;

      beforeEach(() => {
        condition = IssuableFilteredSearchTokenKeys.searchByConditionUrl(null);
      });

      it('should return null', () => {
        expect(condition).toBeNull();
      });
    });

    describe('when found by url', () => {
      let conditions;
      let result;

      beforeEach(() => {
        conditions = IssuableFilteredSearchTokenKeys.getConditions();
        result = IssuableFilteredSearchTokenKeys.searchByConditionUrl(conditions[0].url);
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
        condition = IssuableFilteredSearchTokenKeys.searchByConditionKeyValue(null, null);
      });

      it('should return null', () => {
        expect(condition).toBeNull();
      });
    });

    describe('when found by tokenKey and value', () => {
      let conditions;
      let result;

      beforeEach(() => {
        conditions = IssuableFilteredSearchTokenKeys.getConditions();
        result = IssuableFilteredSearchTokenKeys.searchByConditionKeyValue(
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

  describe('removeTokensForKeys', () => {
    let initTokenKeys;

    beforeEach(() => {
      initTokenKeys = [...IssuableFilteredSearchTokenKeys.get()];
    });

    it('should remove the tokenKeys corresponding to the given keys', () => {
      const [firstTokenKey, secondTokenKey, ...restTokens] = initTokenKeys;
      IssuableFilteredSearchTokenKeys.removeTokensForKeys(firstTokenKey.key, secondTokenKey.key);

      expect(IssuableFilteredSearchTokenKeys.get()).toEqual(restTokens);
    });

    describe('when key is not found', () => {
      beforeEach(() => {
        IssuableFilteredSearchTokenKeys.removeTokensForKeys('bogus');
      });

      it('should keep the token keys unchanged', () => {
        expect(IssuableFilteredSearchTokenKeys.get()).toEqual(initTokenKeys);
      });
    });
  });
});

describe('createFilteredSearchTokenKeys', () => {
  describe.each(['Release'])('when $filter is disabled', (filter) => {
    let tokens;

    beforeEach(() => {
      tokens = createFilteredSearchTokenKeys({
        [`disable${filter}Filter`]: true,
      });
    });

    it('excludes the filter', () => {
      expect(tokens.tokenKeys).not.toContainEqual(
        expect.objectContaining({ tag: filter.toLowerCase() }),
      );
    });
  });
});
