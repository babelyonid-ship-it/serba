# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Packages::Maven::Metadata::SyncService, feature_category: :package_registry do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, group: create(:group)) }
  let_it_be_with_reload(:versionless_package_for_versions) do
    create(:maven_package, name: 'test', version: nil, project: project, package_files: [])
  end

  let_it_be_with_reload(:metadata_file_for_versions) do
    create(:package_file, :xml, package: versionless_package_for_versions)
  end

  let_it_be(:package_file_pending_destruction) do
    create(
      :package_file, :pending_destruction,
      package: versionless_package_for_versions, file_name: Packages::Maven::Metadata.filename
    )
  end

  let(:service) do
    described_class.new(
      container: project, current_user: user, params: { package_name: versionless_package_for_versions.name }
    )
  end

  describe '#execute' do
    let(:create_versions_xml_service_double) { instance_double(::Packages::Maven::Metadata::CreateVersionsXmlService, execute: create_versions_xml_service_response) }
    let(:append_package_file_service_double) { instance_double(::Packages::Maven::Metadata::AppendPackageFileService, execute: append_package_file_service_response) }

    let(:create_versions_xml_service_response) do
      ServiceResponse.success(payload: { changes_exist: true, empty_versions: false, metadata_content: 'test' })
    end

    let(:append_package_file_service_response) do
      ServiceResponse.success(message: 'New metadata package files created')
    end

    subject { service.execute }

    shared_examples 'not instantiating the services' do |*service_classes|
      it "does not instantiate #{service_classes.map { |klass| klass.name.demodulize }.to_sentence}" do
        service.execute

        service_classes.each { |klass| expect(klass).not_to have_received(:new) }
      end
    end

    before do
      allow(::Packages::Maven::Metadata::CreateVersionsXmlService)
        .to receive(:new)
        .with(
          metadata_content: an_instance_of(ObjectStorage::Concern::OpenFile),
          package: versionless_package_for_versions
        )
        .and_return(create_versions_xml_service_double)
      allow(::Packages::Maven::Metadata::AppendPackageFileService)
        .to receive(:new)
        .with(metadata_content: an_instance_of(String), package: versionless_package_for_versions)
        .and_return(append_package_file_service_double)
    end

    context 'with permissions' do
      where(:role, :expected_result) do
        :anonymous  | :rejected
        :developer  | :rejected
        :maintainer | :accepted
      end

      with_them do
        let_it_be(:user) { nil } if params[:role] == :anonymous

        before do
          project.send("add_#{role}", user) unless role == :anonymous
        end

        if params[:expected_result] == :rejected
          it_behaves_like 'returning an error service response', message: 'Not allowed'
        else
          it_behaves_like 'returning a success service response', message: 'New metadata package files created'
        end
      end
    end

    context 'with a maintainer' do
      before_all do
        project.add_maintainer(user)
      end

      context 'with a jar package' do
        before do
          allow(::Packages::Maven::Metadata::CreatePluginsXmlService).to receive(:new)
        end

        context 'with no changes' do
          let(:create_versions_xml_service_response) { ServiceResponse.success(payload: { changes_exist: false }) }

          it_behaves_like 'returning a success service response', message: 'No changes for versions xml'

          it_behaves_like 'not instantiating the services',
            ::Packages::Maven::Metadata::CreatePluginsXmlService,
            ::Packages::Maven::Metadata::AppendPackageFileService
        end

        context 'with changes' do
          let(:create_versions_xml_service_response) do
            ServiceResponse.success(
              payload: { changes_exist: true, empty_versions: false, metadata_content: 'new metadata' }
            )
          end

          it_behaves_like 'returning a success service response', message: 'New metadata package files created'

          it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreatePluginsXmlService

          context 'with empty versions' do
            let(:create_versions_xml_service_response) do
              ServiceResponse.success(payload: { changes_exist: true, empty_versions: true })
            end

            before do
              allow(service.send(:versionless_package_for_versions)).to receive(:destroy!)
            end

            it_behaves_like 'returning a success service response',
              message: 'Versionless package for versions destroyed'

            it_behaves_like 'not instantiating the services',
              ::Packages::Maven::Metadata::CreatePluginsXmlService,
              ::Packages::Maven::Metadata::AppendPackageFileService

            it 'destroys the versionless package for versions' do
              service.execute

              expect(service.send(:versionless_package_for_versions)).to have_received(:destroy!)
            end
          end
        end

        context 'with a too big maven metadata file for versions' do
          before do
            metadata_file_for_versions.update!(size: 100.megabytes)
          end

          it_behaves_like 'returning an error service response', message: 'Metadata file for versions is too big'

          it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreatePluginsXmlService
        end

        context 'with an error from the create versions xml service' do
          let(:create_versions_xml_service_response) { ServiceResponse.error(message: 'metadata_content is invalid') }

          it_behaves_like 'returning an error service response', message: 'metadata_content is invalid'

          it_behaves_like 'not instantiating the services',
            ::Packages::Maven::Metadata::CreatePluginsXmlService,
            ::Packages::Maven::Metadata::AppendPackageFileService
        end

        context 'with an error from the append package file service' do
          let(:append_package_file_service_response) { ServiceResponse.error(message: 'metadata content is not set') }

          it_behaves_like 'returning an error service response', message: 'metadata content is not set'

          it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreatePluginsXmlService
        end

        context 'without a package name' do
          let(:service) { described_class.new(container: project, current_user: user, params: { package_name: nil }) }

          it_behaves_like 'returning an error service response', message: 'Blank package name'

          it_behaves_like 'not instantiating the services',
            ::Packages::Maven::Metadata::CreatePluginsXmlService,
            ::Packages::Maven::Metadata::AppendPackageFileService,
            ::Packages::Maven::Metadata::CreateVersionsXmlService
        end

        context 'without a versionless package for version' do
          before do
            versionless_package_for_versions.update!(version: '2.2.2')
          end

          it_behaves_like 'returning a success service response',
            message: 'Non existing versionless package(s). Nothing to do.'

          it_behaves_like 'not instantiating the services',
            ::Packages::Maven::Metadata::CreatePluginsXmlService,
            ::Packages::Maven::Metadata::AppendPackageFileService,
            ::Packages::Maven::Metadata::CreateVersionsXmlService
        end

        context 'without a metadata package file for versions' do
          before do
            versionless_package_for_versions.package_files.update_all(file_name: 'test.txt')
          end

          it_behaves_like 'returning a success service response',
            message: 'Non existing versionless package(s). Nothing to do.'

          it_behaves_like 'not instantiating the services',
            ::Packages::Maven::Metadata::CreatePluginsXmlService,
            ::Packages::Maven::Metadata::AppendPackageFileService,
            ::Packages::Maven::Metadata::CreateVersionsXmlService
        end

        context 'without a project' do
          let(:service) do
            described_class.new(
              container: nil, current_user: user, params: { package_name: versionless_package_for_versions.name }
            )
          end

          it_behaves_like 'returning an error service response', message: 'Not allowed'

          it_behaves_like 'not instantiating the services',
            ::Packages::Maven::Metadata::CreatePluginsXmlService,
            ::Packages::Maven::Metadata::AppendPackageFileService,
            ::Packages::Maven::Metadata::CreateVersionsXmlService
        end
      end

      context 'with a maven plugin package' do
        let_it_be(:versionless_package_name_for_plugins) do
          versionless_package_for_versions.maven_metadatum.app_group.tr('.', '/')
        end

        let_it_be_with_reload(:versionless_package_for_plugins) do
          create(
            :maven_package,
            name: versionless_package_name_for_plugins, version: nil, project: project, package_files: []
          )
        end

        let_it_be_with_reload(:metadata_file_for_plugins) do
          create(:package_file, :xml, package: versionless_package_for_plugins)
        end

        let(:create_plugins_xml_service_double) { instance_double(::Packages::Maven::Metadata::CreatePluginsXmlService, execute: create_plugins_xml_service_response) }
        let(:create_plugins_xml_service_response) { ServiceResponse.success(payload: { changes_exist: false }) }

        before do
          allow(::Packages::Maven::Metadata::CreatePluginsXmlService)
            .to receive(:new)
            .with(
              metadata_content: an_instance_of(ObjectStorage::Concern::OpenFile),
              package: versionless_package_for_plugins
            )
            .and_return(create_plugins_xml_service_double)
          allow(::Packages::Maven::Metadata::AppendPackageFileService)
            .to receive(:new)
            .with(metadata_content: an_instance_of(String), package: versionless_package_for_plugins)
            .and_return(append_package_file_service_double)
        end

        context 'with no changes' do
          let(:create_versions_xml_service_response) { ServiceResponse.success(payload: { changes_exist: false }) }

          it_behaves_like 'returning a success service response', message: 'No changes for versions xml'

          it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::AppendPackageFileService
        end

        context 'with changes in the versions xml' do
          let(:create_versions_xml_service_response) do
            ServiceResponse.success(
              payload: { changes_exist: true, empty_versions: false, metadata_content: 'new metadata' }
            )
          end

          it_behaves_like 'returning a success service response', message: 'New metadata package files created'

          context 'with changes in the plugin xml' do
            let(:create_plugins_xml_service_response) do
              ServiceResponse.success(
                payload: { changes_exist: true, empty_plugins: false, metadata_content: 'new metadata' }
              )
            end

            it_behaves_like 'returning a success service response', message: 'New metadata package files created'
          end

          context 'with empty versions' do
            let(:create_versions_xml_service_response) do
              ServiceResponse.success(payload: { changes_exist: true, empty_versions: true })
            end

            let(:create_plugins_xml_service_response) do
              ServiceResponse.success(payload: { changes_exist: true, empty_plugins: true })
            end

            before do
              allow(service.send(:versionless_package_for_versions)).to receive(:destroy!)
              allow(service.send(:metadata_package_file_for_plugins).package).to receive(:destroy!)
            end

            it_behaves_like 'returning a success service response',
              message: 'Versionless package for versions destroyed'

            it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::AppendPackageFileService

            it 'destroys the versionless packages for versions and plugins', :aggregate_failures do
              service.execute

              expect(service.send(:versionless_package_for_versions)).to have_received(:destroy!)
              expect(service.send(:metadata_package_file_for_plugins).package).to have_received(:destroy!)
            end
          end

          context 'with a too big maven metadata file for plugins' do
            before do
              metadata_file_for_plugins.update!(size: 100.megabytes)
            end

            it_behaves_like 'returning an error service response', message: 'Metadata file for plugins is too big'
          end

          context 'with an error from the create versions xml service' do
            let(:create_plugins_xml_service_response) { ServiceResponse.error(message: 'metadata_content is invalid') }

            it_behaves_like 'returning an error service response', message: 'metadata_content is invalid'

            it_behaves_like 'not instantiating the services',
              ::Packages::Maven::Metadata::CreateVersionsXmlService,
              ::Packages::Maven::Metadata::AppendPackageFileService
          end

          context 'with an error from the append package file service' do
            let(:create_plugins_xml_service_response) do
              ServiceResponse.success(
                payload: { changes_exist: true, empty_plugins: false, metadata_content: 'new metadata' }
              )
            end

            let(:append_package_file_service_response) { ServiceResponse.error(message: 'metadata content is not set') }

            it_behaves_like 'returning an error service response', message: 'metadata content is not set'

            it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreateVersionsXmlService
          end

          context 'without a versionless package for plugins' do
            before do
              versionless_package_for_plugins.update!(version: '2.2.2')
            end

            it_behaves_like 'returning a success service response', message: 'New metadata package files created'

            it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreatePluginsXmlService
          end

          context 'without a metadata package file for versions' do
            before do
              versionless_package_for_versions.package_files.update_all(file_name: 'test.txt')
            end

            it_behaves_like 'returning a success service response', message: 'No changes for plugins xml'

            it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreateVersionsXmlService
          end

          context 'without a metadata package file for plugins' do
            before do
              versionless_package_for_plugins.package_files.update_all(file_name: 'test.txt')
            end

            it_behaves_like 'returning a success service response', message: 'New metadata package files created'

            it_behaves_like 'not instantiating the services', ::Packages::Maven::Metadata::CreatePluginsXmlService
          end
        end
      end
    end
  end
end
