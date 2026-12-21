// Sorted so that a selector reordering what it was given does not count as a change
export const scopeInputsSignature = (scopeInputs) =>
  JSON.stringify(
    scopeInputs.map((scope) => ({
      ...scope,
      permissions: [...scope.permissions].sort(),
      resourceIds: scope.resourceIds && [...scope.resourceIds].sort(),
    })),
  );
