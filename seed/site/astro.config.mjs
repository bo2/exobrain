// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

export default defineConfig({
  site: 'https://exobrain.diy',
  // Addresses the site used before each section got one page of its own name.
  redirects: {
    '/story': '/',
    '/why': '/compounding-knowledge/',
    '/how-its-used': '/compounding-knowledge/',
    '/concepts/how-knowledge-lands': '/quality-gates/',
    '/concepts/building-knowledge': '/distilled-knowledge/',
    '/concepts/knowledge-and-workspaces': '/knowledge-and-workspaces/',
    '/concepts/scopes': '/scopes/',
    '/concepts/skills-and-tools': '/skills-and-tools/',
    '/evidence': '/behavioral-tests/',
    '/proving-a-change': '/behavioral-tests/',
    '/concepts/staying-current': '/portability/',
    '/philosophy': '/collaboration/',
  },
  integrations: [
    starlight({
      title: 'Exobrain',
      customCss: ['@fontsource/bangers/400.css', '@fontsource/comic-neue/700.css', './src/styles/custom.css'],
      components: {
        Header: './src/components/Header.astro',
        Footer: './src/components/Footer.astro',
        ThemeSelect: './src/components/ThemeSelect.astro',
      },
      description:
        'A version-controlled knowledge base your AI agent loads as context, so it works with knowledge of your world instead of starting cold every session.',
      social: [
        { icon: 'github', label: 'GitHub', href: 'https://github.com/bo2/exobrain' },
      ],
      editLink: {
        baseUrl: 'https://github.com/bo2/exobrain/edit/main/seed/site/',
      },
      sidebar: [
        { label: 'The picture version', link: '/' },
        { label: 'Compounding knowledge', slug: 'compounding-knowledge' },
        { label: 'Quality gates', slug: 'quality-gates' },
        { label: 'Distilled knowledge', slug: 'distilled-knowledge' },
        { label: 'Knowledge and workspaces', slug: 'knowledge-and-workspaces' },
        { label: 'Scopes', slug: 'scopes' },
        { label: 'Skills and tools', slug: 'skills-and-tools' },
        { label: 'Behavioral tests', slug: 'behavioral-tests' },
        { label: 'Portability', slug: 'portability' },
        { label: 'Collaboration', slug: 'collaboration' },
        { label: 'Get started', slug: 'start' },
        {
          label: 'Reference',
          collapsed: true,
          items: [
            { label: 'The model', collapsed: true, items: [{ autogenerate: { directory: 'reference/exobrain' } }] },
            {
              label: 'Engineering with agents',
              collapsed: true,
              items: [{ autogenerate: { directory: 'reference/harness-engineering' } }],
            },
          ],
        },
        { label: 'Questions', slug: 'questions' },
        { label: 'Changelog', link: '/changelog/' },
        { label: 'Maintainer', slug: 'maintainer' },
      ],
    }),
  ],
});
