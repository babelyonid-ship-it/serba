import {
  prepareEditFormData,
  prepareCreateFormData,
  prepareDataForApiEdit,
} from '~/repository/utils/edit_form_data_utils';

describe('edit_form_data_utils', () => {
  let formData;

  beforeEach(() => {
    formData = new FormData();
  });

  describe('prepareEditFormData', () => {
    const params = {
      fileContent: 'console.log("Hello World");',
      filePath: 'src/test.js',
      lastCommitSha: 'abc123def456',
      fromMergeRequestIid: '42',
    };

    it('appends all required fields to FormData and returns plain object', () => {
      const result = prepareEditFormData(formData, params);

      expect(result).toEqual({
        file: params.fileContent,
        file_path: params.filePath,
        last_commit_sha: params.lastCommitSha,
        from_merge_request_iid: params.fromMergeRequestIid,
      });
    });

    describe('when forkBranchName is provided', () => {
      let result;

      beforeEach(() => {
        formData.append('branch_name', 'original-branch');

        result = prepareEditFormData(formData, {
          ...params,
          forkBranchName: 'fork-branch',
        });
      });

      it('overrides branch_name with forkBranchName', () => {
        expect(result).toEqual({
          file: params.fileContent,
          file_path: params.filePath,
          last_commit_sha: params.lastCommitSha,
          from_merge_request_iid: params.fromMergeRequestIid,
          branch_name: 'fork-branch',
        });
      });
    });

    describe('when forkBranchName is not provided', () => {
      let result;

      beforeEach(() => {
        result = prepareEditFormData(formData, params);
      });

      it('does not add branch_name', () => {
        expect(result.branch_name).toBeUndefined();
      });
    });
  });

  describe('prepareCreateFormData', () => {
    const params = {
      filePath: 'new-file.md',
      fileContent: '# New File\n\nThis is a new file.',
    };

    it('appends file_name and content to FormData and returns plain object', () => {
      const result = prepareCreateFormData(formData, params);

      expect(result).toEqual({
        file_name: params.filePath,
        content: params.fileContent,
      });
    });

    it('handles empty file content', () => {
      const emptyParams = { ...params, fileContent: '' };
      const result = prepareCreateFormData(formData, emptyParams);

      expect(result).toEqual({
        file_name: params.filePath,
        content: '',
      });
    });

    it('handles file paths with special characters', () => {
      const specialParams = {
        ...params,
        filePath: 'docs/special file (with spaces & symbols).txt',
      };
      const result = prepareCreateFormData(formData, specialParams);

      expect(result.file_name).toBe(specialParams.filePath);
    });

    it('handles multiline content with different line endings', () => {
      const multilineParams = {
        ...params,
        fileContent: 'Line 1\nLine 2\r\nLine 3\rLine 4',
      };
      const result = prepareCreateFormData(formData, multilineParams);

      expect(result.content).toBe(multilineParams.fileContent);
    });
  });

  describe('prepareDataForApiEdit', () => {
    describe('when branch_name is not provided', () => {
      let result;

      beforeEach(() => {
        const originalFormData = {
          original_branch: 'main',
          commit_message: 'Update file content',
        };

        result = prepareDataForApiEdit(originalFormData);
      });

      it('returns branch and commit_message', () => {
        expect(result).toEqual({
          branch: 'main',
          commit_message: 'Update file content',
        });
      });
    });

    describe('when branch_name equals original_branch', () => {
      let result;

      beforeEach(() => {
        const originalFormData = {
          branch_name: 'main',
          original_branch: 'main',
          commit_message: 'Update file content',
        };

        result = prepareDataForApiEdit(originalFormData);
      });

      it('returns branch and commit_message', () => {
        expect(result).toEqual({
          branch: 'main',
          commit_message: 'Update file content',
        });
      });
    });

    describe('when creating a new branch', () => {
      let result;

      beforeEach(() => {
        const originalFormData = {
          branch_name: 'feature-branch',
          original_branch: 'main',
          commit_message: 'Add new feature',
        };

        result = prepareDataForApiEdit(originalFormData);
      });

      it('includes start_branch', () => {
        expect(result).toEqual({
          branch: 'feature-branch',
          commit_message: 'Add new feature',
          start_branch: 'main',
        });
      });
    });

    describe('when creating a new branch from a commit SHA', () => {
      let sha;
      let result;

      beforeEach(() => {
        sha = 'b83d6e391c22777fca1ed3012fce84f633d7fed0';

        result = prepareDataForApiEdit({
          branch_name: 'feature-branch',
          original_branch: sha,
          commit_message: 'Add new feature',
        });
      });

      it('includes start_sha', () => {
        expect(result).toEqual({
          branch: 'feature-branch',
          commit_message: 'Add new feature',
          start_sha: sha,
        });
      });
    });

    describe('when both branch_name and original_branch are provided', () => {
      let result;

      beforeEach(() => {
        const originalFormData = {
          branch_name: 'develop',
          original_branch: 'main',
          commit_message: 'Merge changes',
        };

        result = prepareDataForApiEdit(originalFormData);
      });

      it('uses branch_name over original_branch', () => {
        expect(result).toEqual({
          branch: 'develop',
          commit_message: 'Merge changes',
          start_branch: 'main',
        });
      });
    });

    it.each([
      ['empty', ''],
      ['null', null],
      ['undefined', undefined],
    ])('handles %s branch_name by falling back to original_branch', (_, branchName) => {
      const originalFormData = {
        branch_name: branchName,
        original_branch: 'main',
        commit_message: 'Fix bug',
      };

      const result = prepareDataForApiEdit(originalFormData);

      expect(result).toEqual({
        branch: 'main',
        commit_message: 'Fix bug',
      });
    });

    it('handles special characters in branch names', () => {
      const originalFormData = {
        branch_name: 'feature/special-chars_123',
        original_branch: 'main',
        commit_message: 'Add feature with special chars',
      };

      const result = prepareDataForApiEdit(originalFormData);

      expect(result).toEqual({
        branch: 'feature/special-chars_123',
        commit_message: 'Add feature with special chars',
        start_branch: 'main',
      });
    });
  });
});
