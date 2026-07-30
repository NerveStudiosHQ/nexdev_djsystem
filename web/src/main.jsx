import React from 'react';
import { createRoot } from 'react-dom/client';

import './index.css';
import './lib/audio.js';

import App from './App.jsx';
import { applySettingsToDom, getStoreSnapshot, subscribeStore } from './lib/store.js';
import { initUiScale } from './lib/scale.js';

initUiScale();

let appliedSettings = getStoreSnapshot().settings;
applySettingsToDom(appliedSettings);

subscribeStore(() => {
  const next = getStoreSnapshot().settings;
  if (next === appliedSettings) return;
  appliedSettings = next;
  applySettingsToDom(next);
});

class Boundary extends React.Component {
  constructor(props) {
    super(props);
    this.state = { failed: false };
    this.handleReload = this.handleReload.bind(this);
  }

  static getDerivedStateFromError() {
    return { failed: true };
  }

  componentDidCatch(error, info) {
    console.error('[nexdev_djsystem] UI crashed', error, info);
  }

  handleReload() {
    this.setState({ failed: false });
  }

  render() {
    if (!this.state.failed) return this.props.children;

    return (
      <div className="fixed inset-0 flex items-center justify-center">
        <div className="dj-glass w-88 rounded-xl2 border border-line p-5 shadow-glass">
          <p className="text-md font-medium text-text-hi">The DJ interface stopped responding</p>
          <p className="mt-1.5 text-sm text-text-mid">
            Press Escape to close it, then open the booth again. The details were written to the
            browser console.
          </p>
          <button
            type="button"
            onClick={this.handleReload}
            className="mt-4 rounded-lg bg-accent px-3 py-1.5 text-sm font-medium text-white"
          >
            Try again
          </button>
        </div>
      </div>
    );
  }
}

if (typeof document !== 'undefined') {
  document.addEventListener('contextmenu', (event) => event.preventDefault());
  document.addEventListener('dragstart', (event) => event.preventDefault());
}

function getContainer() {
  let container = document.getElementById('root');
  if (!container) {
    container = document.createElement('div');
    container.id = 'root';
    document.body.appendChild(container);
  }
  return container;
}

createRoot(getContainer()).render(
  <Boundary>
    <App />
  </Boundary>
);
