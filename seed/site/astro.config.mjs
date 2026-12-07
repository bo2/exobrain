// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

export default defineConfig({
  site: 'https://exobrain.diy',
  // Addresses the site used before each section got one page of its own name.
  redirects: {
    '/story': '/',
    '/why': '/what-is-an-exobrain/',
    '/how-its-used': '/what-is-an-exobrain/',
    '/compounding-knowledge': '/what-is-an-exobrain/',
    '/concepts/how-knowledge-lands': '/quality-gates/',
    '/concepts/building-knowledge': '/quality-gates/',
    '/distilled-knowledge': '/quality-gates/',
    '/concepts/knowledge-and-workspaces': '/knowledge-and-workspaces/',
    '/concepts/scopes': '/scopes/',
    '/concepts/skills-and-tools': '/skills-and-tools/',
    '/evidence': '/behavioral-tests/',
    '/proving-a-change': '/behavioral-tests/',
    '/concepts/staying-current': '/multi-agent/',
    '/portability': '/multi-agent/',
    '/philosophy': '/collaboration/',
  },
  integrations: [
    starlight({
      title: 'Exobrain',
      // the SVG splash is Starlight's default favicon; these serve browsers that cannot show an SVG one
      head: [
        { tag: 'link', attrs: { rel: 'icon', href: '/favicon.ico', sizes: '32x32' } },
        { tag: 'link', attrs: { rel: 'apple-touch-icon', href: '/apple-touch-icon.png' } },
      ],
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
        { label: 'What an exobrain is', slug: 'what-is-an-exobrain' },
        { label: 'Quality gates', slug: 'quality-gates' },
        { label: 'Knowledge and workspaces', slug: 'knowledge-and-workspaces' },
        { label: 'Scopes', slug: 'scopes' },
        { label: 'Skills and tools', slug: 'skills-and-tools' },
        { label: 'Behavioral tests', slug: 'behavioral-tests' },
        { label: 'Multi-agent', slug: 'multi-agent' },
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
