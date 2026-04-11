if exists('g:loaded_syllabify') | finish | endif
let g:loaded_syllabify = 1

let g:syllabify_debounce_ms = get(g:, 'syllabify_debounce_ms', 300)
let g:syllabify_filetypes = get(g:, 'syllabify_filetypes', ['markdown', 'text'])
let g:syllabify_highlight = get(g:, 'syllabify_highlight', 'Comment')

let s:job = v:null
let s:pending_buf = -1
let s:pending_counts = []
let s:timers = {}
let s:dir = expand('<sfile>:p:h')
let s:lbuf = ['']
let s:sign_group = 'syllabify'

function! s:setup_signs() abort
  if get(s:, 'signs_defined', 0) | return | endif
  for i in range(1, 99)
    call sign_define('Syl' . i, {'text': printf('%2d', i), 'texthl': g:syllabify_highlight})
  endfor
  let s:signs_defined = 1
endfunction

function! s:apply(bufnr, counts) abort
  if !bufloaded(a:bufnr) | return | endif
  call sign_unplace(s:sign_group, {'buffer': a:bufnr})
  let lnum = 1
  for n in a:counts
    if n >= 1 && n <= 99
      call sign_place(0, s:sign_group, 'Syl' . n, a:bufnr, {'lnum': lnum})
    endif
    let lnum += 1
  endfor
endfunction

function! s:process_line(line) abort
  if a:line ==# 'ready'
    return
  elseif a:line ==# '<<<END>>>'
    if s:pending_buf >= 0 && !empty(s:pending_counts)
      call s:apply(s:pending_buf, s:pending_counts)
    endif
    let s:pending_buf = -1
    let s:pending_counts = []
  elseif a:line =~# '^\d\+$'
    call add(s:pending_counts, str2nr(a:line))
  endif
endfunction

if has('nvim')
  function! s:on_stdout(id, data, event) abort
    let s:lbuf[-1] .= a:data[0]
    call extend(s:lbuf, a:data[1:])
    while len(s:lbuf) > 1
      call s:process_line(remove(s:lbuf, 0))
    endwhile
  endfunction

  function! s:job_alive() abort
    return s:job > 0 && jobwait([s:job], 0)[0] == -1
  endfunction

  function! s:start_job(cmd, root) abort
    return jobstart(a:cmd, {
          \ 'on_stdout': function('s:on_stdout'),
          \ 'stderr_buffered': v:true,
          \ 'cwd': a:root,
          \ })
  endfunction

  function! s:job_send(data) abort
    call chansend(s:job, a:data)
  endfunction
else
  function! s:out_cb(channel, line) abort
    call s:process_line(a:line)
  endfunction

  function! s:job_alive() abort
    return s:job isnot v:null && job_status(s:job) ==# 'run'
  endfunction

  function! s:start_job(cmd, root) abort
    return job_start(a:cmd, {
          \ 'out_cb': function('s:out_cb'),
          \ 'out_mode': 'nl',
          \ 'err_io': 'null',
          \ 'cwd': a:root,
          \ })
  endfunction

  function! s:job_send(data) abort
    call ch_sendraw(s:job, a:data)
  endfunction
endif

function! s:ensure_job() abort
  if s:job_alive() | return | endif
  let root = fnamemodify(s:dir, ':h')
  let s:pending_buf = -1
  let s:pending_counts = []
  let s:lbuf = ['']
  let s:job = s:start_job(['uv', 'run', 'python', root . '/serve.py'], root)
endfunction

function! s:send(bufnr) abort
  call s:ensure_job()
  if !bufloaded(a:bufnr) | return | endif
  let lines = getbufline(a:bufnr, 1, '$')
  if !empty(lines) && lines[-1] ==# ''
    let lines = lines[:-2]
  endif
  let s:pending_buf = a:bufnr
  let s:pending_counts = []
  call s:job_send(join(lines, "\n") . "\n<<<END>>>\n")
endfunction

function! s:schedule(bufnr) abort
  if has_key(s:timers, a:bufnr)
    call timer_stop(s:timers[a:bufnr])
  endif
  let s:timers[a:bufnr] = timer_start(g:syllabify_debounce_ms, {-> s:send(a:bufnr)})
endfunction

function! s:enable() abort
  call s:setup_signs()
  call s:ensure_job()
  setlocal signcolumn=yes
  augroup syllabify_buf
    autocmd! * <buffer>
    autocmd TextChanged,TextChangedI <buffer> call s:schedule(bufnr('%'))
  augroup END
  call s:schedule(bufnr('%'))
endfunction

function! s:disable() abort
  augroup syllabify_buf | autocmd! * <buffer> | augroup END
  let bnr = bufnr('%')
  call sign_unplace(s:sign_group, {'buffer': bnr})
  setlocal signcolumn&
  if has_key(s:timers, bnr)
    call timer_stop(s:timers[bnr])
    unlet s:timers[bnr]
  endif
endfunction

function! SyllabifyEnable() abort
  let b:syllabify_enabled = 1
  call s:enable()
endfunction

function! SyllabifyDisable() abort
  let b:syllabify_enabled = 0
  call s:disable()
endfunction

function! SyllabifyToggle() abort
  if get(b:, 'syllabify_enabled', 0)
    call SyllabifyDisable()
  else
    call SyllabifyEnable()
  endif
endfunction

command! SyllabifyEnable call SyllabifyEnable()
command! SyllabifyDisable call SyllabifyDisable()
command! SyllabifyToggle call SyllabifyToggle()

augroup syllabify_auto
  autocmd!
  autocmd FileType * if index(g:syllabify_filetypes, &filetype) >= 0 |
        \   call SyllabifyEnable() |
        \ endif
augroup END
