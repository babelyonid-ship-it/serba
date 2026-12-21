# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Ci::Parsers::Coverage::JacocoPathResolver, feature_category: :code_testing do
  let(:worktree_paths) { nil }
  let(:resolver) { described_class.new(modified_files, worktree_paths: worktree_paths) }

  describe '#resolve' do
    let(:modified_files) { %w[src/main/java/org/acme/ExampleResource.java] }
    let(:package_name) { 'org/acme' }
    let(:sourcefile_name) { 'ExampleResource.java' }
    let(:group_names) { [] }

    subject(:resolved_path) do
      resolver.resolve(package_name: package_name, sourcefile_name: sourcefile_name, group_names: group_names)
    end

    it 'resolves a single-module path' do
      expect(resolved_path).to eq('src/main/java/org/acme/ExampleResource.java')
    end

    context 'when sourcefile_name is blank' do
      let(:sourcefile_name) { '' }

      it 'returns nil' do
        expect(resolved_path).to be_nil
      end
    end

    context 'when no merge request file matches the relative path boundary' do
      let(:modified_files) do
        %w[
          src/main/myorg/acme/ExampleResource.java
          src/main/org/acme/ExampleResource.java.bak
        ]
      end

      it 'returns nil' do
        expect(resolved_path).to be_nil
      end
    end

    context 'when file is at the repository root without prefix directories' do
      let(:modified_files) { %w[org/acme/ExampleResource.java] }

      it 'resolves exact relative path matches' do
        expect(resolved_path).to eq('org/acme/ExampleResource.java')
      end

      context 'when group names are present' do
        let(:group_names) { ['org'] }
        let(:modified_files) { %w[org/acme/ExampleResource.java org/src/main/java/org/acme/ExampleResource.java] }

        it 'does not match the group against the package path of a repository root file' do
          expect(resolved_path).to eq('org/src/main/java/org/acme/ExampleResource.java')
        end
      end
    end

    context 'when package_name is empty (default package)' do
      let(:modified_files) { %w[module1/src/main/java/RootApp.java] }
      let(:package_name) { '' }
      let(:sourcefile_name) { 'RootApp.java' }
      let(:group_names) { ['module1'] }

      it 'resolves the sourcefile without leading slashes' do
        expect(resolved_path).to eq('module1/src/main/java/RootApp.java')
      end
    end

    context 'when disambiguating duplicate relative paths with flat groups' do
      let(:package_name) { 'com/acme' }
      let(:sourcefile_name) { 'App.java' }
      let(:group_names) { ['module1'] }

      context 'when root module directories match group names' do
        let(:modified_files) do
          %w[
            module10/src/main/java/com/acme/App.java
            module1/src/main/java/com/acme/App.java
            module2/src/main/java/com/acme/App.java
          ]
        end

        it 'matches only the exact root directory segment' do
          expect(resolved_path).to eq('module1/src/main/java/com/acme/App.java')
        end
      end

      context 'when modules live in nested subdirectories' do
        let(:modified_files) do
          %w[
            services/module2/src/main/java/com/acme/App.java
            services/module1/src/main/java/com/acme/App.java
          ]
        end

        it 'matches the ordered subdirectory segment' do
          expect(resolved_path).to eq('services/module1/src/main/java/com/acme/App.java')
        end
      end

      context 'when only another module is modified in the MR and worktree_paths contains the matching module' do
        let(:modified_files) { %w[module2/src/main/java/com/acme/App.java] }
        let(:worktree_paths) do
          %w[
            module1/src/main/java/com/acme/App.java
            module2/src/main/java/com/acme/App.java
          ]
        end

        it 'returns nil instead of matching the other modified module' do
          expect(resolved_path).to be_nil
        end
      end

      context 'when group name does not match any directory in MR or worktree' do
        let(:group_names) { ['myapp-module1'] }
        let(:modified_files) { %w[mod-a/src/main/java/com/acme/App.java] }
        let(:worktree_paths) { %w[mod-a/src/main/java/com/acme/App.java] }

        it 'falls back to the first matching merge request path' do
          expect(resolved_path).to eq('mod-a/src/main/java/com/acme/App.java')
        end

        context 'when worktree_paths does not contain the sourcefile basename' do
          let(:worktree_paths) { %w[README.md] }

          it 'falls back to the first matching merge request path' do
            expect(resolved_path).to eq('mod-a/src/main/java/com/acme/App.java')
          end
        end

        context 'when worktree_paths contains additional unmodified duplicate files' do
          let(:modified_files) { %w[mod-b/src/main/java/com/acme/App.java] }
          let(:worktree_paths) do
            %w[
              mod-a/src/main/java/com/acme/App.java
              mod-b/src/main/java/com/acme/App.java
            ]
          end

          it 'skips the sourcefile instead of risking cross-module misattribution' do
            expect(resolved_path).to be_nil
          end
        end
      end
    end

    context 'when disambiguating with nested groups' do
      let(:package_name) { 'com/acme' }
      let(:sourcefile_name) { 'App.java' }
      let(:group_names) { %w[backend auth] }

      context 'when both modules are modified in the MR' do
        let(:modified_files) do
          %w[
            frontend/auth/src/main/java/com/acme/App.java
            backend/auth/src/main/java/com/acme/App.java
          ]
        end

        it 'matches the full nested group hierarchy' do
          expect(resolved_path).to eq('backend/auth/src/main/java/com/acme/App.java')
        end
      end

      context 'when only the other module is modified in the MR and worktree_paths has the real match' do
        let(:modified_files) { %w[frontend/auth/src/main/java/com/acme/App.java] }
        let(:worktree_paths) do
          %w[
            backend/auth/src/main/java/com/acme/App.java
            frontend/auth/src/main/java/com/acme/App.java
          ]
        end

        it 'returns nil instead of falling back to the innermost group segment' do
          expect(resolved_path).to be_nil
        end
      end

      context 'when only the other nested subdirectory module is modified and worktree_paths has the real match' do
        let(:modified_files) { %w[services/frontend/auth/src/main/java/com/acme/App.java] }
        let(:worktree_paths) do
          %w[
            services/backend/auth/src/main/java/com/acme/App.java
            services/frontend/auth/src/main/java/com/acme/App.java
          ]
        end

        it 'returns nil instead of matching the modified module by innermost segment' do
          expect(resolved_path).to be_nil
        end
      end

      context 'when an outer group is a display label and the inner group matches a module directory' do
        let(:group_names) { ['All Services', 'billing'] }
        let(:modified_files) do
          %w[
            services/auth/src/main/java/com/acme/App.java
            services/billing/src/main/java/com/acme/App.java
          ]
        end

        it 'disambiguates using the innermost group segment' do
          expect(resolved_path).to eq('services/billing/src/main/java/com/acme/App.java')
        end
      end
    end

    context 'when worktree_paths is nil' do
      let(:package_name) { 'com/acme' }
      let(:sourcefile_name) { 'App.java' }
      let(:worktree_paths) { nil }

      context 'with a flat group that does not match the only modified MR module' do
        let(:group_names) { ['module1'] }
        let(:modified_files) { %w[module2/src/main/java/com/acme/App.java] }

        it 'falls back to the merge request path without cross-module worktree filtering' do
          expect(resolved_path).to eq('module2/src/main/java/com/acme/App.java')
        end
      end

      context 'with nested groups sharing an innermost segment with the only modified MR module' do
        let(:group_names) { %w[backend auth] }
        let(:modified_files) { %w[frontend/auth/src/main/java/com/acme/App.java] }

        it 'matches the merge request path via the innermost segment without worktree context' do
          expect(resolved_path).to eq('frontend/auth/src/main/java/com/acme/App.java')
        end
      end
    end
  end
end
