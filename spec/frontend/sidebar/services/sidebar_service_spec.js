import SidebarService, { gqClient } from '~/sidebar/services/sidebar_service';
import reviewerRereviewMutation from 'ee_else_ce/sidebar/queries/reviewer_rereview.mutation.graphql';

describe('SidebarService', () => {
  let service;

  beforeEach(() => {
    service = new SidebarService({ fullPath: 'group/project', iid: 1 });
    jest.spyOn(gqClient, 'mutate').mockResolvedValue({});
  });

  afterEach(() => {
    SidebarService.singleton = null;
  });

  describe('requestReview', () => {
    describe('when none is chosen', () => {
      beforeEach(() => {
        service.requestReview(5);
      });

      it('sends no level', () => {
        expect(gqClient.mutate).toHaveBeenCalledWith({
          mutation: reviewerRereviewMutation,
          variables: {
            userId: 'gid://gitlab/User/5',
            projectPath: 'group/project',
            iid: '1',
            duoCodeReviewLevel: undefined,
          },
        });
      });
    });

    it('sends the chosen level', () => {
      service.requestReview(5, 'STANDARD');

      expect(gqClient.mutate).toHaveBeenCalledWith({
        mutation: reviewerRereviewMutation,
        variables: {
          userId: 'gid://gitlab/User/5',
          projectPath: 'group/project',
          iid: '1',
          duoCodeReviewLevel: 'STANDARD',
        },
      });
    });
  });
});
