/* Generic client-side search, date filter, sorting and pagination.
   Presentation only: it never alters form values, request payloads or routes. */
(function () {
  'use strict';

  function icon(id, cls) {
    return '<svg class="icon sm ' + (cls || '') + '" aria-hidden="true"><use href="#' + id + '"></use></svg>';
  }

  function setup(table) {
    var id = table.id;
    var tbody = table.tBodies[0];
    if (!id || !tbody) return;
    var allRows = Array.prototype.slice.call(tbody.querySelectorAll('tr[data-row]'));
    if (!allRows.length) return;
    var emptyRow = tbody.querySelector('tr[data-empty]');
    var footer = document.querySelector('[data-pagination-for="' + id + '"]');
    var search = document.querySelector('[data-filter-for="' + id + '"]');
    var dateFilter = document.querySelector('[data-date-for="' + id + '"]');
    var rowsSelect = footer && footer.querySelector('[data-rows]');
    var countLabel = footer && footer.querySelector('[data-count]');
    var pagesBox = footer && footer.querySelector('[data-pages]');
    var state = { page: 1, perPage: rowsSelect ? parseInt(rowsSelect.value, 10) : 10, filtered: allRows.slice() };

    function matches(row) {
      if (search) {
        var q = search.value.trim().toLowerCase();
        if (q && row.textContent.toLowerCase().indexOf(q) === -1) return false;
      }
      if (dateFilter && dateFilter.value !== 'all') {
        var raw = row.getAttribute('data-date');
        if (!raw) return false;
        var when = new Date(raw);
        if (isNaN(when.getTime())) return false;
        var days = { '30d': 30, '90d': 90, '365d': 365 }[dateFilter.value];
        if (days && (Date.now() - when.getTime()) / 86400000 > days) return false;
      }
      return true;
    }

    function pageNumbers(total, current) {
      var out = [];
      if (total <= 7) {
        for (var i = 1; i <= total; i++) out.push(i);
        return out;
      }
      var start = Math.max(2, current - 1);
      var end = Math.min(total - 1, current + 1);
      if (current <= 3) { start = 2; end = 4; }
      if (current >= total - 2) { start = total - 3; end = total - 1; }
      out.push(1);
      if (start > 2) out.push('…');
      for (var j = start; j <= end; j++) out.push(j);
      if (end < total - 1) out.push('…');
      out.push(total);
      return out;
    }

    function render() {
      state.filtered = allRows.filter(matches);
      var total = Math.max(1, Math.ceil(state.filtered.length / state.perPage));
      if (state.page > total) state.page = total;
      var start = (state.page - 1) * state.perPage;
      var visible = state.filtered.slice(start, start + state.perPage);
      allRows.forEach(function (r) { r.hidden = true; });
      visible.forEach(function (r) { r.hidden = false; });
      if (emptyRow) emptyRow.hidden = state.filtered.length !== 0;

      if (countLabel) countLabel.textContent = 'of ' + state.filtered.length + ' rows';
      if (pagesBox) {
        pagesBox.innerHTML = '';
        function add(label, target, disabled, active, symbol) {
          var b = document.createElement('button');
          b.type = 'button';
          b.innerHTML = symbol ? icon(symbol) : label;
          if (disabled) b.disabled = true;
          if (active) b.className = 'active';
          b.setAttribute('aria-label', label);
          if (!disabled) b.addEventListener('click', function () { state.page = target; render(); });
          pagesBox.appendChild(b);
        }
        add('First page', 1, state.page === 1, false, 'i-chevrons-left');
        add('Previous page', state.page - 1, state.page === 1, false, 'i-chevron-left');
        pageNumbers(total, state.page).forEach(function (p) {
          if (p === '…') {
            var span = document.createElement('span');
            span.className = 'ellipsis';
            span.textContent = '…';
            pagesBox.appendChild(span);
          } else {
            add('Page ' + p, p, false, p === state.page);
          }
        });
        add('Last page', total, state.page === total, false, 'i-chevron-right');
        add('Next page', state.page + 1, state.page === total, false, 'i-chevron-right');
      }
    }

    if (search) search.addEventListener('input', function () { state.page = 1; render(); });
    if (dateFilter) dateFilter.addEventListener('change', function () { state.page = 1; render(); });
    if (rowsSelect) rowsSelect.addEventListener('change', function () {
      state.perPage = parseInt(rowsSelect.value, 10);
      state.page = 1;
      render();
    });

    Array.prototype.forEach.call(table.querySelectorAll('th[data-sort]'), function (th) {
      var index = Array.prototype.indexOf.call(th.parentNode.children, th);
      var asc = true;
      th.style.cursor = 'pointer';
      th.setAttribute('title', 'Sort by ' + th.textContent.trim());
      th.addEventListener('click', function () {
        var sorted = state.filtered.slice().sort(function (a, b) {
          var ca = a.cells[index] ? a.cells[index].textContent.trim().toLowerCase() : '';
          var cb = b.cells[index] ? b.cells[index].textContent.trim().toLowerCase() : '';
          return ca < cb ? (asc ? -1 : 1) : ca > cb ? (asc ? 1 : -1) : 0;
        });
        asc = !asc;
        sorted.forEach(function (r) { tbody.appendChild(r); });
        render();
      });
    });

    render();
  }

  document.addEventListener('DOMContentLoaded', function () {
    Array.prototype.forEach.call(document.querySelectorAll('table[data-table]'), setup);
  });
})();
