vim9script

set rtp^=.
runtime plugin/conduit.vim
import autoload 'conduit.vim' as conduit

conduit.ParseConduitOpenArgs('testhost')
const conn = conduit.Connection.new('testhost', 22, null_job, false)
const script = getscriptinfo()->filter((_, info) => !info.autoload && info.name =~# '/autoload/conduit.vim$')[0]
const group = 'ConduitUpdateNetrwControlPath'

# argadd leaves the current buffer unchanged. Hooks must belong to each remote
# target, even when the current buffer is owned by another plugin such as vimrw.
enew
file vimrw://local/write-hook-test
const unrelated = bufnr()
for transport in ['Rsync', 'Scp']
	const scheme = tolower(transport)
	const paths = ['/tmp/hook-one', '/tmp/hook-two']
	const targets = paths->mapnew((_, path) => $'{scheme}://testhost/{path}')
	const Open = function($'<SNR>{script.sid}_OpenFiles{transport}')
	const command_var = $'netrw_{scheme}_cmd'
	const before = $'original {scheme} command'
	g:[command_var] = before
	g:netrw_rsync_sep = 'original separator'
	for attempt in range(2)
		call(Open, [conn, 'argadd', paths, targets])
		assert_equal(unrelated, bufnr())
		const hooks = autocmd_get({group: group})
		assert_equal(transport == 'Rsync' ? 8 : 4, len(hooks))
		assert_equal([], hooks->copy()->filter((_, hook) => hook.bufnr == unrelated))
		# This previously raised E121 on the unrelated buffer.
		doautocmd <nomodeline> BufWritePre
		doautocmd <nomodeline> BufWritePost
		assert_equal(before, g:[command_var])
		for i in range(len(targets))
			const target = bufnr(targets[i])
			execute $'noautocmd buffer {target}'
			assert_equal(paths[i], b:conduit_remote_path)
			doautocmd <nomodeline> BufWritePre
			assert_equal(getbufvar(target, $'{scheme}_cmd'), g:[command_var])
			if transport == 'Rsync' | assert_equal(':', g:netrw_rsync_sep) | endif
			doautocmd <nomodeline> BufWritePost
			assert_equal(before, g:[command_var])
			assert_equal('original separator', g:netrw_rsync_sep)
		endfor
		execute $'noautocmd buffer {unrelated}'
	endfor
	for target in targets
		execute $'bwipeout! {bufnr(target)}'
	endfor
	unlet g:[command_var]
endfor
unlet g:netrw_rsync_sep
bwipeout!

if !empty(v:errors)
	writefile(v:errors, '/dev/stderr')
	cquit
endif
qa!
