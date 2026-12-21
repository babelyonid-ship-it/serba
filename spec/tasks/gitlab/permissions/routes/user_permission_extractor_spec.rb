# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Tasks::Gitlab::Permissions::Routes::UserPermissionExtractor, feature_category: :permissions do
  let(:dir) { Dir.mktmpdir }
  let(:shared_helper_file) { File.join(dir, 'helpers.rb') }
  let(:endpoint_file) { File.join(dir, 'endpoint.rb') }

  let(:extractor) { described_class.new(helper_files: [shared_helper_file, endpoint_file]) }

  before do
    File.write(shared_helper_file, <<~RUBY)
      module Helpers
        def authorize_read_thing!
          authorize! :read_thing, user_project
        end

        def authorize_local!
          authorize! :read_shared, user_project
        end

        def authorize_without_literal!
          authorize! params[:permission], user_project
        end

        def unrelated_helper
          authorize! :read_unrelated, user_project
        end

        def authorize_twice!
          authorize! :read_one, user_project
        end

        def authorize_twice!
          authorize! :read_two, user_project
        end
      end
    RUBY

    File.write(endpoint_file, <<~RUBY)
      class Endpoint
        helpers do
          def authorize_local!
            authorize! :read_local, user_project
          end
        end

        post ':id/things' do
          authorize!(:create_thing, user_project)
        end

        get ':id/things' do
          authorize_read_thing!
          unrelated_helper
        end

        get ':id/other' do
          authorize_without_literal!
          find_project!(params[:id])
        end

        put ':id/things' do
          authorize!(:update_thing, user_project) if params[:force]
          authorize!(:admin_thing, user_project) unless params[:force]
          params[:x] && authorize!(:read_x, user_project)
        end

        delete ':id/things' do
          authorize_any!([:delete_thing, :admin_thing], user_project)
          authorize_any!([:read_thing], user_project)
        end

        get ':id/local' do
          authorize_local!
        end

        get ':id/lambda', requirements: proc { authorize!(:read_lambda, x) } do
          authorize!(:read_verb_block, user_project)
        end

        get ':id/empty' do
        end

        get ':id/bare' do
          authorize!
          authorize_unknown!
          authorize_twice!
          check = -> { authorize!(:read_lambda_body, user_project) }
          authorize!(:read_loop, user_project) while false
          for x in [] do authorize!(:read_for, user_project) end
          check = lambda { authorize!(:read_lambda_call, user_project) }
          check = proc { authorize!(:read_proc_call, user_project) }
          check = Proc.new { authorize!(:read_proc_new, user_project) }
          with_admin_mode_bypass! { authorize!(:read_bypass, user_project) }
        end

        get ':id/multiline',
          requirements: { id: /.+/ } do
          authorize!(:read_multiline, user_project)
        end
      end
    RUBY
  end

  after do
    FileUtils.rm_rf(dir)
  end

  describe '#checks_for' do
    subject(:checks) { extractor.checks_for(endpoint_file, line) }

    context 'with authorize! in the endpoint block' do
      let(:line) { 8 }

      it { is_expected.to have_attributes(required: Set[:create_thing], found?: true) }
    end

    context 'with an authorize_* helper' do
      let(:line) { 12 }

      it 'follows the helper one level and ignores other helpers' do
        is_expected.to have_attributes(required: Set[:read_thing], found?: true)
      end
    end

    context 'with no literal check' do
      let(:line) { 17 }

      it { is_expected.to have_attributes(required: be_empty, found?: false) }
    end

    context 'with checks inside conditionals' do
      let(:line) { 22 }

      it 'ignores them' do
        is_expected.to have_attributes(required: be_empty, found?: false)
      end
    end

    context 'with authorize_any!' do
      let(:line) { 28 }

      it 'requires only a single-permission list, and counts the check as found' do
        is_expected.to have_attributes(required: Set[:read_thing], found?: true)
      end
    end

    context 'with a helper defined in the endpoint file and elsewhere' do
      let(:line) { 33 }

      it 'uses the definition in the endpoint file' do
        is_expected.to have_attributes(required: Set[:read_local])
      end
    end

    context 'with another block on the same line as the endpoint block' do
      let(:line) { 37 }

      it 'reads the endpoint block' do
        is_expected.to have_attributes(required: Set[:read_verb_block])
      end
    end

    context 'with an empty endpoint block' do
      let(:line) { 41 }

      it { is_expected.to have_attributes(required: be_empty, found?: false) }
    end

    context 'with authorize! without arguments, an unknown helper, a helper defined twice, a lambda and loops' do
      let(:line) { 44 }

      it 'merges both helper definitions, counts ordinary blocks and skips the rest' do
        is_expected.to have_attributes(required: Set[:read_one, :read_two, :read_bypass], found?: true)
      end
    end

    context 'with an endpoint call that spans lines' do
      where(:line) { [57, 58] }

      with_them do
        it 'reads the block from the line of the call or of `do`' do
          is_expected.to have_attributes(required: Set[:read_multiline], found?: true)
        end
      end
    end

    context 'when no block starts on the line' do
      let(:line) { 9 }

      it { is_expected.to have_attributes(found?: false) }
    end
  end
end
