use GakuUra;
sub DYM(){'もしかして:'}
sub main{
	GakuUra::GakuUra(shift);
	return 0 if EXITED;
	my $u = urldecode($ENV{'REQUEST_URI'}//'');
	my $d = $GakuUra::d_root.$u;
	my $reason = '';
	my $q = index($u,'?')>-1?'':substr($u,index($u,'?'));
	$u = rreplace($u, $q);
	if ($u eq '' || $u eq '/'){
		$reason = 'トップページがありません。';
	} elsif (-d $d || str_ends_with($u,'/')){
		$reason = '存在しない、またはindex.*ファイルが無いディレクトリです。';
	} elsif (-e $d || '/'.basename(__FILE__)eq$u){
		$reason = 'このURLは無効です。';
	} elsif (index($u,'index.') > -1){
		my $e = substr($u, 0, rindex($u,'index.'));
		$reason = DYM.'<a href="'.$e.'">'.$e.'</a>';
	} elsif (index($u,'.') < 0){
		$reason = DYM;
		foreach my $p('html','php','cgi'){
			$reason .= '<a href="'.$u.'.'.$p.$q.'">'.$u.'.'.$p.$q.'</a>、';
		}
	} else {
		my $e = rindex($u,'.')<0?'':substr($u, rindex($u,'.'));
		my $u = rreplace($u, $e, '/');
		$reason = DYM.'<a href="'.$u.$q.'">'.$u.$q.'</a>';
	}
	GakuUra::content_type('text/html');
	GakuUra::not_found(1, $reason);
	0;
}
1;
__END__
