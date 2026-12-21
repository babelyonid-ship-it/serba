import { mountWikiTemplates } from '~/wikis/mount_templates';
import groupWikiPagesQuery from 'ee/wikis/graphql/group_wiki_pages.query.graphql';

mountWikiTemplates({ wikiPagesQuery: groupWikiPagesQuery });
