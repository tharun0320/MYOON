import { useEffect, useId, useRef, useState } from 'react';
import { Link } from 'react-router';
import { Button } from '../../../shared/ui/Button';
import { Icon } from '../../../shared/ui/Icon';
import { Panel } from '../../../shared/ui/Panel';
import { canViewPaymentsHint } from '../../payments/domain/payments-access';
import { useActiveStore } from '../../stores/active-store';
import { SUPPORT_LIMITS } from '../domain/support-types';
import { HELP_ARTICLES, HELP_CATEGORIES, POPULAR_HELP, type HelpArticle, type HelpCategory } from './help-content';

const categories = Object.keys(HELP_CATEGORIES) as HelpCategory[];

export function HelpCenter() {
  const [search, setSearch] = useState('');
  const [category, setCategory] = useState<HelpCategory>();
  const [topic, setTopic] = useState<string>();
  const searchRef = useRef<HTMLInputElement>(null);
  const resultsRef = useRef<HTMLHeadingElement>(null);
  const searchId = useId();
  const resultsId = useId();
  const terms = search.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const searching = terms.length > 0 || category !== undefined || topic !== undefined;
  const results = HELP_ARTICLES.filter((article) => {
    if (topic !== undefined) return article.id === topic;
    if (category !== undefined && article.category !== category) return false;
    const haystack = `${article.question} ${article.answer} ${article.keywords ?? ''} ${HELP_CATEGORIES[article.category].label}`.toLowerCase();
    return terms.every((term) => haystack.includes(term));
  });
  const resultCount = results.length === 0 ? 'No matching help topics' : `${results.length} ${results.length === 1 ? 'topic' : 'topics'} found`;

  useEffect(() => {
    if (topic !== undefined) resultsRef.current?.focus();
  }, [topic]);

  function clearSearch() {
    setSearch('');
    setCategory(undefined);
    setTopic(undefined);
    searchRef.current?.focus();
  }

  function showTopic(id: string) {
    setSearch('');
    setCategory(undefined);
    setTopic(id);
  }

  return (
    <>
      <Panel title="Help Center" className="support-search-panel">
        <div className="support-search" role="search" aria-label="Help Center">
          <label htmlFor={searchId} className="visually-hidden">Search help</label>
          <Icon name="search" size={19} />
          <input
            ref={searchRef} id={searchId} type="search" className="field__control"
            value={search} maxLength={SUPPORT_LIMITS.search} autoComplete="off"
            placeholder="Search help topics"
            onChange={(event) => { setSearch(event.target.value); setTopic(undefined); setCategory(undefined); }}
          />
        </div>
        <p className="visually-hidden" role="status">
          {searching ? results.length === 0 ? 'Help search has no matches.' : `Help search found ${results.length} ${results.length === 1 ? 'topic' : 'topics'}.` : ''}
        </p>
        {!searching && (
          <div className="support-popular">
            <h3>Popular topics</h3>
            <ul>
              {POPULAR_HELP.map(({ articleId, label }) => (
                <li key={articleId}><Button variant="secondary" size="sm" onClick={() => { showTopic(articleId); }}>{label}<Icon name="chevronRight" size={14} /></Button></li>
              ))}
            </ul>
          </div>
        )}
      </Panel>

      <div className="support-help-grid">
        <Panel title="Help categories" className="support-categories-panel">
          <ul className="support-categories">
            {categories.map((item) => (
              <li key={item}>
                <button
                  type="button" aria-pressed={category === item}
                  onClick={() => { setCategory(category === item ? undefined : item); setSearch(''); setTopic(undefined); }}
                >
                  <Icon name={HELP_CATEGORIES[item].icon} size={18} />
                  <span>{HELP_CATEGORIES[item].label}</span>
                  <Icon name="chevronRight" size={15} />
                </button>
              </li>
            ))}
          </ul>
        </Panel>

        {searching ? (
          <section className="panel support-results" aria-labelledby={resultsId}>
            <div className="panel__head support-results__head">
              <h2 id={resultsId} ref={resultsRef} tabIndex={-1} className="panel__title">Search results</h2>
              <Button size="sm" variant="ghost" onClick={clearSearch}>Clear help search</Button>
            </div>
            <div className="panel__body">
              <p className="support-quiet">{resultCount}</p>
              {results.length === 0 ? (
                <p className="support-quiet support-search-empty">Check your spelling or try a broader search such as orders or store settings.</p>
              ) : (
                <div className="support-articles">
                  {results.map((article) => <HelpAnswer key={article.id} article={article} open={topic === article.id} />)}
                </div>
              )}
            </div>
          </section>
        ) : (
          <Panel title="FAQs" className="support-results">
            <div className="support-articles">
              {HELP_ARTICLES.map((article) => <HelpAnswer key={article.id} article={article} />)}
            </div>
          </Panel>
        )}
      </div>
    </>
  );
}

function HelpAnswer({ article, open }: { article: HelpArticle; open?: boolean }) {
  const { can, membership, basePath } = useActiveStore();
  const link = article.link;
  const linkAccess = {
    '': true,
    orders: can('orders.view_and_advance'),
    products: true,
    inventory: true,
    payments: canViewPaymentsHint(membership.role, membership.storeStatus),
    store: true,
    team: can('team.view'),
  };
  return (
    <details className="support-article" open={open}>
      <summary><span>{article.question}</span><Icon name="chevronDown" size={15} /></summary>
      <p>{article.answer}</p>
      {link !== undefined && linkAccess[link.to] && (
        <Link className="support-text-link" to={link.to === '' ? basePath : `${basePath}/${link.to}`}>{link.label}<Icon name="arrowRight" size={16} /></Link>
      )}
    </details>
  );
}
