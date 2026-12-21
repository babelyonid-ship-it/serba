export const fileContentsId = (diffFile) => {
  return `diff-content-${diffFile.file_hash}`;
};

const createDiffUrl = (diffFile) => {
  const url = new URL(window.location);
  url.searchParams.set('file', diffFile.file_hash);
  return url;
};

export const createFileUrl = (diffFile) => {
  const url = createDiffUrl(diffFile);
  url.hash = fileContentsId(diffFile);
  return url;
};
