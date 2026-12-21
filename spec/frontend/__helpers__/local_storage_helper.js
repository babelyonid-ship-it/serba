import { useLocalStorageSpy as useSpy } from '@gitlab/frontend-tests/utils';

export { useWithoutLocalStorage } from '@gitlab/frontend-tests/utils';
export const useLocalStorageSpy = () => useSpy({ fn: jest.fn });
