use GakuUra;
sub main{
	my ($g,$f) = @_;
	GakuUra::GakuUra($g);
	return 0 if EXITED;
	GakuUra::content_type('text/'.($f eq'js'?'javascript':$f));
	my $q = $_GET{uc($f)}//(split('&',$GakuUra::url_param))[0];
	my $t = (!exists($_GET{'STANDALONE'})&&$f eq 'css')?css_out($GakuUra::data_dir.'/default/default.css'):'';
	if (not_empty($q) && index($q,'..')<0){
		my $p = $GakuUra::data_dir.h($q);
		$t .= $f eq 'js'?js_out($p,!exists($_GET{'NOTMINIFY'})):css_out($p);
	}
	echo GakuUra::include_lib($t, $f);
	0;
}
1;
__END__
