import { getArcadeOptions } from 'ee/super_sidebar/components/global_search/arcade_options';

describe('getArcadeOptions', () => {
  const labels = (search) => getArcadeOptions(search).map(({ label }) => label);

  describe('when searching for arcade', () => {
    it('returns games', () => {
      expect(labels('Arcade')).toEqual(['Cherry Pick']);
    });
  });

  it.each(['arc', 'che', ' Cherry Pick '])('returns games for word prefix "%s"', (search) => {
    expect(labels(search)).toEqual(['Cherry Pick']);
  });

  describe('when searching for a game by name', () => {
    it('returns a single game', () => {
      expect(getArcadeOptions('cherry')).toEqual([
        {
          id: 'arcade-cherry-pick',
          category: 'Arcade',
          label: 'Cherry Pick',
          url: 'https://arcade-0d52c9.gitlab.io/cherry-pick',
          icon: 'joystick',
          target: '_blank',
        },
      ]);
    });
  });

  it.each(['', '  ', 'a', 're', 'base', 'cad', 'project'])('returns nothing for "%s"', (search) => {
    expect(getArcadeOptions(search)).toEqual([]);
  });
});
