use GakuUra;
sub main{
	GakuUra::GakuUra(shift);
	return 0 if EXITED;
	GakuUra::content_type('text/html');
	my $robots = 1;
	my $page = h($_GET{'Page'}//'index');
	my $html = $conf->{'data_dir'}.'/home/html/'.$page;
	if ($page ne 'index'){
		$robots = $page!~m/^\d+$/o;
		foreach my $i('md','html'){
			if (-f $html.'.'.$i){
				$html .= '.'.$i;
				$GakuUra::ld_json->{'datePublished'} = date('Y-m/d', (lstat($html))[9]);
			}
		}
		if ($page eq 'about'){
			$GakuUra::ld_json->{'@type'} = $GakuUra::ld_json->{'author'}->{'@type'};
			$GakuUra::ld_json->{'name'} = $GakuUra::ld_json->{'author'}->{'name'};
			delete $GakuUra::ld_json->{'author'};
		} else {
			$GakuUra::ld_json->{'@type'} = 'Article';
		}
	} else {
		foreach my $i('md','html'){
			$html.='.'.$i if -f $html.'.'.$i;
		}
		$GakuUra::canonical = rreplace($GakuUra::domain,'/').$GakuUra::u_root;
		$GakuUra::ld_json->{'@type'} = 'WebSite';
	}
	my $r = GakuUra::htmlf('home', $html, {'VERSION',GAKU_URA_VERSION,'TIME',date('Y年m月d日 H時i分')}, $robots);
	GakuUra::not_found(0,'存在しない記事です') if $r;
	$r;
}
1;
__END__
