# perl版 gaku-ura lib
# exitの代わりにquitを使ってください
# fastcgiとcgiに対応したmain関数を作るには、
#gMain(args...)をmainの代わりに呼び出します。(main関数を繰り返します。)
# ヘッダーは最初のechoの前に送信されます。
#一度もechoせずに終了した場合は、残りのヘッダーを自動送信します。
#関数の引数規則: すべてのハッシュと最終引数以外の配列はリファレンス渡し
package GakuUra;
use strict;
use warnings;
use Exporter 'import';
use Carp;
use Cwd ('realpath','getcwd');
use File::Path 'make_path';
use File::Copy 'copy';
use File::Temp 'tempfile';
use Encode ('encode','decode');
use Net::SMTP;
use Sys::Hostname 'hostname';
our @EXPORT = (
	'import','realpath','make_path','copy','basename','dirname','encode','decode',
	'base64_encode','base64_decode','move_uploaded_file',
	'GAKU_URA_VERSION','FILE_APPEND','LOCK_EX',
	'JSON_UNESCAPED_UNICODE','JSON_UNESCAPED_SLASHES',
	'SCANDIR_SORT_NONE','SCANDIR_SORT_DESCENDING',
	'WEEK_LIST','MONTH_LIST','POST_MAX_SIZE','MAX_FILE_UPLOADS',
	'EXTRACT_TYPE','%_GET','%_POST','%_FILES','%_COOKIE',
	'%_SESSION','EXITED','quit','module_exists','min','max',
	'index_p','split_p','trim','to_int','substr_count',
	'str_starts_with','str_ends_with','urlencode','urldecode',
	'date','json_encode','json_decode','readfile',
	'file_get_contents','file_put_contents','scandir',
	'mime_content_type','shell_exec','setcookie','header',
	'http_response_code','echo','array_unique','array_search',
	'h','lf','expelliarmus','lreplace','rreplace','row',
	'encode_a','decode_a','one_time_pass','subrpos','innerHTML',
	'bisect_search','get','get_rows','unlink_by_date','path_list',
	'copy_path','file_extract','file_compress','rmdir_all','read_conf','pass',
	'remove_comment_rows','css_out','js_out','not_empty','list_isset',
	'to_html','get_ip','exit_mv','GakuUraH','clean_request','gMain');
sub GAKU_URA_VERSION(){'9.9.11_perl'}
sub E_HEADER_DISABLE(){'Warning: headers already sent.'}
sub FILE_APPEND(){1}
sub LOCK_EX(){2}
sub JSON_UNESCAPED_UNICODE(){1}
sub JSON_UNESCAPED_SLASHES(){2}
sub SCANDIR_SORT_NONE(){0}
sub SCANDIR_SORT_DESCENDING(){1}
sub GAKU_URA_FILES(){(
	'index.pl','404.pl','css','js','users','gaku-ura/conf','gaku-ura/main',
	'gaku-ura/.htaccess','gaku-ura/data/404','gaku-ura/data/default',
	'gaku-ura/data/users','gaku-ura/data/home/html/GakuUraEX',
	'gaku-ura/data/home/css/GakuUraEX','gaku-ura/data/home/js/GakuUraEX.js',
	'gaku-ura/data/home/html/GakuUraEX.html')}
sub UPGRADE_IGNORE(){(
	'gaku-ura/conf/gaku-ura.conf','gaku-ura/data/default/default.html',
	'gaku-ura/data/default/default.css','gaku-ura/data/users/html/custom',
	'gaku-ura/data/users/message','gaku-ura/data/users/user_list.tsv')}
sub WEEK_LIST(){{
	'ja',['日','月','火','水','木','金','土'],
	'en',['Sun','Mon','Tue','Wed','Thu','Fri','Sat']}}
sub MONTH_LIST(){{
	'ja',['睦月','如月','弥生','卯月','早月','水無月','文月','葉月','長月','神無月','霜月','師走'],
	'en',['January','February','March','April','May','June','July','August','September','October','November','December']}}
sub B64_B(){'./ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'}
sub B64_U(){'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'}
sub B64(){'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'}
sub POST_MAX_SIZE(){1073741824}
sub MAX_FILE_UPLOADS(){500}
our (
	%_GET,%_POST,%_FILES,%_COOKIE,%_SESSION,
	$d_root,$u_root,$doc_root,$data_dir,$nonce,$config_file,%config,
	$here,$url_param,$domain,$referer,$canonical,$ld_json,$system_dir,
	$session_id,$session_dir);
my (%_HEADERS,@__TEMP_FILES__,%__OLD_SESSION__);
my $EXITED = 0;
sub EXITED(){$EXITED}
#fastcgi対応 main関数returnを推奨
sub quit{
	$EXITED = 1;
	0;
}
sub _parse_pfd{
	my $b = shift;
	my ($j, %cl);
	$j = index($b, "\r\n\r\n");#header終位置
	return 1 if $j<0;
	foreach (split("\r\n",substr($b,0,$j))){
		my $s = index($_, ':');
		next if $s < 1;
		my ($h,$c);
		$h = lc(substr($_,0,$s));
		$c = index($_, ';', $s+1);
		if ($h eq 'content-disposition'){
			return 2 if lc(trim(substr($_,$s+1,$c-$s-1)))ne'form-data'||$c<1;
			foreach (split(';',substr($_,$c+1))){
				my $p = index($_, '=');
				$cl{lc(trim(substr($_,0,$p)))}=substr($_,$p+1)=~s/^["']|["']$//ogr if $p>0;
			}
		} elsif ($h eq 'content-type'){
			$cl{'type'} = trim(substr($_,$s+1));
		}
	}
	return 3 unless($cl{'name'});
	my $key = $cl{'name'};
	my $v = substr($b, $j+4);#CRLFCRLF
	if (list_isset(\%cl,'filename','type')){
		my %f = ('name',basename($cl{'filename'}),'tmp_name','','type',$cl{'type'},'size',length $v,'full_path',$cl{'filename'},'error',1);
		my($fp,$tm)=tempfile if $f{'name'}ne'';
		if ($tm && (file_put_contents($tm,$v,LOCK_EX)||!$f{'size'})){
			$f{'tmp_name'} = $tm;
			$f{'error'} = 0;
			push(@__TEMP_FILES__,[$fp,$tm,$key]);
		} else {
			close $fp if defined $fp;
			$f{'error'} = 1;
		}
		if (exists $_FILES{$key}){
			foreach my $k(keys %f){
				if (ref $_FILES{$key}->{$k} eq 'ARRAY'){
					push(@{$_FILES{$key}->{$k}}, $f{$k});
				} else {
					$_FILES{$key}->{$k} = [$_FILES{$key}->{$k},$f{$k}];
				}
			}
		} else {
			$_FILES{$key} = \%f;
		}
	} else {
		$v = lf($v);
		if (exists($_POST{$key})&&$key=~m/\[\]$/o){
			if (ref($_POST{$key}) eq 'ARRAY'){
				push(@{$_POST{$key}},$v);
			} else {
				$_POST{$key} = [$_POST{$key},$v];
			}
		} else {
			$_POST{$key} = $v;
		}
	}
}
sub _parse_mpf{
	my ($c,$content_l) = @_;
	my ($bdr,$bd,$buf,$s);
	$bdr = $c=~s/^(multipart\/form-data;\s*boundary=)//ogir;
	if ($bdr eq ''){
		http_response_code(400);
		warn 'boundary!';
	}
	$bd = '--'.$bdr;
	$bdr = $bd."\r\n";
	$bd = "\r\n".$bd;
	$buf = '';
	$s = 0;
	for (my $r=0;defined($b=<STDIN>)&&$r<$content_l;$r+=length($b)){
		if ($b eq $bdr){
			if ($s){
				$buf=substr($buf,0,length($buf)-2) if substr($buf,-2)eq"\r\n";
				_parse_pfd($buf);
			} else {
				$s = 1;
			}
			$buf = '';
		} else {
			$buf .= $b;
		}
	}
	if ($buf ne ''){
		my $i = rindex($buf, $bd);
		$buf=substr($buf,0,$i) if$i>-1;
		_parse_pfd($buf);
	}
}
sub _parse_str{
	my ($s,$r,$d) = ($_[0],\$_[1],$_[2]//'&');
	foreach (split($d,$s)){
		my ($k,$v) = split('=',$_,2);
		$$r->{trim(urldecode($k))}=lf(urldecode($v//'')) if not_empty($k);
	}
}
sub move_uploaded_file{
	my ($f,$t) = @_;
	for (my $i = 0;$i < @__TEMP_FILES__;++$i){
		my ($p,$n) = @{$__TEMP_FILES__[$i]};
		if ($n eq $f && -f $f){
			my $r = copy($f,$t)&&close $p&&unlink $f;
			$__TEMP_FILES__[$i]->[0] = undef;
			return $r;
		}
	}
	0;
}
sub module_exists{
	return 0 if !$_[0];
	my $m = $_[0]=~s/::/\//ogr;
	foreach my $i(@INC){
		return 1 if -e $i.'/'.$m || -e $i.'/'.$m.'.pm';
	}
	0;
}
sub max{
	my $m = $_[0]// 0;
	$_>$m?$m=$_:next foreach @_;
	$m;
}
sub min{
	my $m = $_[0]// 0;
	$_<$m?$m=$_:next foreach @_;
	$m;
}
#エスケープシーケンス付き文字検索
sub index_p{
	my ($s,$p,$i) = @_;
	$i //= 0;
	while (($i=index($s,$p,$i)) > -1){
		if ($i > 0){
			return $i if substr($s,$i-1,1)ne'\\';
			$i += 1+length $p;
		} else {
			return $i;
		}
	}
	-1;
}
sub split_p{
	my ($p,$s) = @_;
	my @l = ();
	while ($s ne ''){
		my $i = index_p($s, $p);
		if ($i > -1){
			push(@l, substr($s,0,$i));
			$s = substr($s, $i+length($p));
		} else {
			push(@l, $s);
			last;
		}
	}
	@l;
}
sub trim{(shift//'')=~s/^[\s\r\n]+|[\s\r\n]+$//ogr;}
sub to_int{
	if ((shift//'') =~ m/^([+-]?\d+)/o){
		return int $1;
	}
	0;
}
sub substr_count{
	my ($s,$n) = @_;
	return 0 if !defined $s || !defined $n;
	my $c = 0;
	++$c while($s=~m/\Q$n\E/g);
	$c;
}
sub str_starts_with{
	substr($_[0]//'',0,length($_[1]//''))eq$_[1]//'';
}
sub str_ends_with{
	substr($_[0]//'',-length($_[1]//''))eq$_[1]//'';
}
sub urldecode{
	(shift//'')=~tr/+/ /r=~s/%([A-F0-9]{2})/pack('C',hex($1))/oigre;
}
sub urlencode{
	(shift//'')=~s/([^ A-Z0-9])/'%'.uc(unpack('H2',$1))/oiger=~s/ /\+/gr;
}
sub date{
	my ($f,$t) = ($_[0]//'',$_[1]// time());
	my ($ss,$m,$hh,$dd,$mm,$yy,$wd,$yd,$idt) = localtime($t);
	my %h = ('Y',$yy+1900,'m',$mm,'d',$dd,'H',$hh,'i',$m,'s',$ss,'w',$wd,'y',$yd);
	while (my ($k,$v)=each(%h)){
		$v=sprintf('%02d',$v) if grep{$_ eq $k}('m','d','H','i','s');
		$f =~ s/\Q$k\E/$v/g;
	}
	$f;
}
#jsonは配列の中に配列や連想配列があっても展開せずスカラーとみなす
#第一引数はリファレンスで与えること
sub json_encode{
	my ($v,$f,$d) = ($_[0],$_[1]// 0,$_[2]// 512);
	return '{}' if !$v || !ref $v || $d<1;
	my $is_sla = ($f>>(JSON_UNESCAPED_SLASHES-1))&1;
	my $c = sub{
		my $a = lf(shift//'')=~s/\n/\\n/ogr;
		$a =~ s/\\/\\\\/og;
		$a =~ s/\//\\\//og if !$is_sla;
		$a =~ s/"/\\"/og;
		$a eq to_int($a)?$a:'"'.$a.'"';
	};
	my @j = ();
	if (ref $v eq 'HASH'){
		while (my ($k,$v) = each(%$v)){
			my $l = $c->($k).':';
			if (ref $v){
				$l .= json_encode($v,$f,--$d);
			} else {
				$l .= $c->($v);
			}
			push(@j, $l);
		}
		return '{'.row(join(',',@j)).'}';
	} elsif (ref $v eq 'ARRAY'){
		foreach my $i(@$v){
			if (ref $i){
				push(@j,json_encode($i,$f,--$d));
			} else {
				push(@j,$c->($i));
			}
		}
		return '['.join(',',@j).']';
	} else {
		return $c->($$v);
	}
}
sub json_decode{
	my ($v,$f,$d) = (trim($_[0]//''),$_[1]// 0,$_[2]// 512);
	my ($s,$e) = (substr($v,0,1),substr($v,-1));
	return if $d < 0 || $s ne '{' || $e ne '}';
	my $r;
	eval{
		no warnings;
		require JSON::PP;
		$r = JSON::PP::decode_json($v);
	};
	$r;
}
sub base64_encode{
	my ($r,$s,$l) = @_;#(string,文字セット,長さ4倍数)
	my @b = unpack('C*', $r//'');
	$s //= B64;
	$l //= 1;
	my $i = 0;
	my $o = '';
	while ($i < @b){
		my $c1 = $b[$i++];
		$o .= substr($s, $c1 >> 2, 1);
		$c1 = ($c1 & 3) << 4;
		if ($i >= @b){
			$o .= substr($s, $c1, 1);
			last;
		}
		my $c2 = $b[$i++];
		$c1 |= $c2 >> 4;
		$o .= substr($s, $c1, 1);
		$c1 = ($c2 & 15) << 2;
		if ($i >= @b){
			$o .= substr($s, $c1, 1);
			last;
        }
		my $c3 = $b[$i++];
		$c1 |= $c3 >> 6;
		$o .= substr($s, $c1, 1);
		$o .= substr($s, $c3 & 63, 1);
	}
	$o.='='x(length($o)%4) if $l;
	$o;
}
sub base64_decode{
	my ($r,$s) = @_;#(string,文字セット)
	$s //= B64;
	$r =~ s/\s//og;
	$r =~ s/=+$//o;
	my $o = '';
	my $b = 0;
	my $t = 0;
	foreach my $c(split(//, $r)){
		my $v = index($s, $c);
		return $o if $v<0;
		$b = ($b << 6) | $v;
		$t += 6;
		if ($t >= 8){
			$t -= 8;
            $o .= chr(($b >> $t) & 0xFF);
        }
    }
    $o;
}
sub basename{
	my $f = rreplace((shift//'')=~s/\\/\//ogr,'/');
	my $i = rindex($f,'/');
	$f=substr($f,$i+1) if $i>-1;
	$f;
}
sub dirname{
	my ($p,$l) = @_;
	$l //= 1;
	return $p if $l<1;
	return '/' if $p eq '/';
	return '.' if index(rreplace($p,'/'),'/')==-1&&index(rreplace($p,'\\'),'\\');
	$p =~ s/([\\\/][^\\\/]+[\\\/]*){$l}$//;
	$p =~ s/\.\././og;
	$p =~ s/\.\//./og;
	$p='/' if $p eq '';
	$p;
}
sub readfile{
	_send_header();
	open(my $fp, '<:raw', shift) or return 0;
	binmode STDOUT;
	$| = 1;
	local $SIG{PIPE} = 'IGNORE';
	my $b;
	while (my $n=read($fp,$b,65536)){
		return close $fp if !print $b;
	}
	close $fp;
}
sub file_get_contents{
	my $f = shift//'';
	return '' if !(-f $f);
	my $r = '';
	open(my $fp, '<:raw', $f) or return $r;
	$r.=$_ while <$fp>;
	close $fp;
	$r;
}
sub file_put_contents{
	my ($f,$c,$b) = @_;
	return 0 if !defined $f || !defined $c;
	$b //= 0;
	my $m = '>';
	$m='>>' if ($b>>(FILE_APPEND-1))&1;
	open(my $fp, $m, $f) or return 0;
	flock($fp,2) if ($b>>(LOCK_EX))&1;
	binmode $fp;
	print $fp $c;
	close $fp;
	length $c;
}
sub scandir{
	my ($d,$o) = @_;
	$o //= SCANDIR_SORT_NONE;
	my @r = ();
	my @fl = ();
	my @fd = ();
	return @r if $d eq '' || !(-d $d);
	opendir(my $dp, $d) or return @r;
	while (my $f = readdir($dp)){
		if ($o == SCANDIR_SORT_NONE){
			push(@r, $f);
		} else {
			(-d($d.'/'.$f))?push(@fd, $f):push(@fl,$f);
		}
	}
	closedir($dp);
	return @r if $o == SCANDIR_SORT_NONE;
	push(@r, sort @fd);
	push(@r, sort @fl);
	@r;
}
sub mime_content_type{
	my $f = shift//'';
	return '' if !(-e $f);
	return 'inode/directory' if -d $f;
	my $i = get($f, 1);
	my $b = lc basename($f);
	my $j = rindex($b, '.');
	my $x = $b;
	if ($j > 0){
		$x = substr($b, $j +1);
	} elsif ($j == 0){
		$x = substr($b, 1);
	}
	if (-B $f){
		$i = lc $i;
		foreach ('png','gif','bmp','jpeg','webp'){
			return 'image/'.$_ if index($i,$_)>-1;
		}
		return 'application/vnd.sqlite3' if str_starts_with($i,'sqlite format 3');
		return 'application/x-executable' if index($i,'elf')>-1 || $x eq 'elf';
		return 'application/pdf' if index($i,'pdf')>-1;
		return 'audio/x-wav' if index($i,'wavefmt')>-1;
		return 'video/mpeg' if index($i,'mp4')>-1;
		return 'image/'.$1 if $x=~m/^(png|gif|bmp|jpeg|webp)$/o;
		return 'image/jpeg' if $x eq 'jpg';
		return 'image/vnd.microsoft.icon' if $x eq 'ico';
		return 'application/'.$1 if $x=~m/^(pdf|zip|tar|gzip)$/o;
		return 'application/gzip' if $x eq 'gz';
		return 'audio/mpeg' if $x eq 'mp3';
		return 'audio/x-wav' if $x eq 'wav';
		return 'video/mpeg' if $x=~m/^(mp4|mpeg)$/oi;
		return 'application/octet-stream';
	}
	if (str_starts_with($i,'#!/') || str_starts_with($i,'#! /')){
		foreach ('php','perl','python','ruby','sh','lisp'){
			return 'text/x-'.$_ if $i=~m/$_.*$/;
		}
		return 'application/x-httpd-cgi';
	} elsif (str_starts_with($i,'<')){
		return 'text/x-php' if str_starts_with($i,'<?php');
		return 'application/xml' if str_starts_with($i,'<?xml');
		return 'text/html' if str_starts_with($i,'<!DOCTYPE html');
	}
	return 'text/html' if $x=~m/^(html|htm|shtml|shtm)$/o;
	return 'text/markdown' if $x eq 'md';
	return 'text/css' if $x eq 'css';
	return 'text/javascript' if $x eq 'js';
	return 'application/'.$1 if $x=~m/^(json|xml)$/o;
	return 'text/x-php' if $x=~m/^(php|phps)$/o;
	return 'text/x-python' if $x eq 'py';
	return 'text/x-perl' if $x eq 'pl' || $x eq 'pm';
	'text/plain';
}
#(string $cmd):string
sub shell_exec{
	my (@cmd) = @_;
	my $l;
	open(my $p, '-|', @cmd) or return undef;
	$l.=$_ while <$p>;
	close $p;
	$l//'';
}
#セッション・クッキー
sub setcookie{
	my ($k,$v,$e,$p) = @_;
	return 0 if !$_[0];
	my ($ss,$m,$hh,$dd,$mm,$yy,$wd,$yd,$idt) = gmtime();
	my $i = sprintf('%s, %02d %s %04d %02d:%02d:%02d GMT',substr(WEEK_LIST->{'en'}->[$wd],0,3),$dd,substr(MONTH_LIST->{'en'}->[$mm],0,3),$yy+1900,$hh,$m,$ss);
	my $h = 'Set-Cookie: '.$_[0].'='.urlencode($_[1]//'').'; Expires='.$i.'; Max-Age='.(($e//time())-time()).'; Path='.($_[3]//'/').'; SameSite=Strict; HttpOnly';
	$h.='; Secure' if $ENV{'HTTPS'};
	$_HEADERS{$h} = '';
}
#(header):void
sub header{
	if (%_HEADERS < 1){
		Carp::carp E_HEADER_DISABLE;
		return print E_HEADER_DISABLE;
	}
	my $h = trim(row(shift//''));
	if (index($h,':')+1){
		my ($k, $v) = split(':', $h);
		$k =~ s/(-[a-z])/uc($1)/oe;
		$_HEADERS{ucfirst($k)} = trim($v);
		http_response_code(302) if $k eq 'Location';
	} else {
		$_HEADERS{$h} = '';
	}
}
sub _send_header(){
	if (scalar%_HEADERS > 0 && $ENV{'REQUEST_METHOD'}){
		header('Strict-Transport-Security:max-age=63072000;includeSubDomains;') if $ENV{'HTTPS'};
		print 'Content-Type: '.($_HEADERS{'Content-Type'}//'text/html;')."\n";
		delete $_HEADERS{'Content-Type'};
		while (my ($k,$v) = each %_HEADERS){
			print $k;
			print ': '.$v if $v ne'';
			print "\n";
		}
		%_HEADERS = ();
		print "\n";
	}
}
sub http_response_code{
	my ($c,$m) = @_;
	return $ENV{'REDIRECT_STATUS'}||200 if !defined $c;
	if (!$m){
		if($c==200){$m='OK';}
		elsif($c==201){$m='Created';}
		elsif($c==301){$m='Moved Permanently';}
		elsif($c==302){$m='Found';}
		elsif($c==400){$m='Bad Request';}
		elsif($c==401){$m='Unauthorized';}
		elsif($c==403){$m='Forbidden';}
		elsif($c==404){$m='Not Found';}
		elsif($c==500){$m='Internal Server Error';}
		elsif($c==502){$m='Bad Gateway';}
		elsif($c==503){$m='Service Unavailable';}
		else{$m='Not OK';}
	}
	$ENV{'REDIRECT_STATUS'} = $c;
	header('Status: '.$c.' '.$m);
}
sub echo{
	return if EXITED;
	_send_header;
	print $_//'' foreach @_;
}
#(list...):list
sub array_unique{
	my %c = ();
	grep {!$c{'k'.$_}++} @_;
}
#($search,@array):bool
sub array_search{
	my ($s, @a) = @_;
	return -1 if !$s || @a<1;
	for (my $i = 0;$i < @a;++$i){
		return $i if $a[$i]eq$s;
	}
	-1;
}
#「../」の解決 ($base,$add):string
sub _path{
	my ($a,$b) = @_;
	$b = lreplace($b,'/');
	while ($b=~m/\.\.\//o){
		$a = dirname($a);
		$b = lreplace($b,'../');
	}
	rreplace($a.'/'.lreplace($b=~s/\.\///ogr,'/'),'/');
}
sub h{(shift//'')=~s/</&lt;/ogr=~s/>/&gt;/ogr=~s/"/&quot;/ogr=~s/'/&#39;/ogr;}
sub lf{(shift//'')=~s/\r\n/\n/ogr=~s/\r/\n/ogr;}
#埋め込みとjs禁止エスケープ
sub expelliarmus{(shift//'')=~s/<\/?(script|iframe|embed|object).*>//oigr;}
#基本的な置換はsを使うように
#先頭で見つかったときのみ置換(str,left,replace=''):string
sub lreplace{
	my ($s,$left,$to) = @_;
	$to //= '';
	return $to.substr($s,length($left)) if($left//'')ne''&&str_starts_with($s,$left);
	$s;
}
#末尾で(str,right,replace=''):string
sub rreplace{
	my ($s,$right,$to) = @_;
	$to //= '';
	return substr($s,0,rindex($s,$right)).$to if($right//'')ne''&&str_ends_with($s,$right);
	$s;
}
#改行除去
sub row{(shift//'')=~tr/\r\n//dr;}
#base64_URLencode
sub encode_a{base64_encode(shift//'',B64_U,0);}
#base64_URLdecode
sub decode_a{base64_decode(shift//'',B64_U);}
#乱数文字列 (min, max):string
sub one_time_pass{
	my ($mn,$mx) = @_;
	$mn //= 32;
	$mx //= 64;
	srand(time()^($$*($$<<7)));
	my $n = int($mn+rand($mx-$mn));
	if (-e '/dev/urandom'){
		my $b;
		open(my $fp, '<:raw', '/dev/urandom');
		read($fp, $b, $n);
		close($fp);
		substr(encode_a($b), -$n);
	} else {
		srand(time()^($$*($$<<7)));
		my $r = '';
		for (my $i = 0;$i < $n;++$i){
			$r .= encode_a(pack('C',hex(int(rand(100)))));
		}
		substr($r, -$n);
	}
}
#開始と終了の文字列で囲まれた中身の文字列
sub subrpos{
	my ($l,$r,$t) = ($_[0]//'',$_[1]//'',$_[2]//'');
	return '' if $l eq '' || $r eq '' || $t eq '';
	my ($n,$s,$e) = (length $l,-1,-1);
	return substr($t,$s+$n,$e-$s-$n) if ($s=index($t,$l))>-1&&($e=index($t,$r,$s+$n))>-1;
	'';
}
sub innerHTML{subrpos('<'.($_[0]//'').'>','</'.($_[0]//'').'>',$_[1]//'');}
#配列探索 (配列リファレンス,行数,探す主キー,逆順か) PHP版と違って二次元配列は非対応
sub bisect_search{
	my ($rows,$n,$search,$rev) = @_;
	return -1 if !ref $rows || !defined $search;
	$rev=0 if !defined $rev;
	my ($left,$right) = (0,$n);
	while ($left < $right){
		my $mid = $left + int(($right - $left) / 2);
		my $m = to_int($rows->[$mid]);
		if ($m == $search){
			return $mid;
		} elsif (($rev&&$m>$search) || (!$rev&&$m<$search)){
			$left = $mid + 1;
		} else {
			$right = $mid;
		}
	}
	-1;
}
#任意の一つの行
sub get{
	my ($f,$l) = ($_[0]//'',$_[1]//0);
	my $r = '';
	return 0 if $l<1 || !(-f $f);
	open my $fp, '<', $f or return 0;
	while (<$fp>){
		$.==$l and $r=$_ and last;
	}
	close $fp;
	trim($r);
}
#任意の行以降全部
sub get_rows{
	my ($f,$l) = ($_[0]//'',$_[1]//-1);
	my $n = 0;
	my @r = ();
	return @r if $l<0 || !(-f $f);
	--$l;
	open(my $fp, '<', $f) or return @r;
	while (<$fp>){
		chomp;
		push(@r, $_);
		++$n;
	}
	close $fp;
	return $r[-1] if $l<0;
	--$n if !not_empty($r[$n]);
	@r[$l .. $n];
}
#任意時間以上更新ないファイル削除
sub unlink_by_date{
	my ($dir,$ds) = ($_[0]//'',$_[1]//-1);
	return 0 if $dir eq '' || $ds<1 || !(-d $dir);
	opendir(my $dp, $dir);
	while (my $f=readdir($dp)){
		my $p = $dir.'/'.$f;
		unlink $p if -f$p&& time()-(stat($p))[9]>$ds;
	}
	closedir($dp);
}
#パス一覧再帰取得
sub path_list{
	my ($dir,@skip) = @_;
	$dir = rreplace($dir//'','/');
	return () if $dir eq '' || !(-d$dir);
	my @d = ();
	opendir(my $dp, $dir);
	while (my $f=readdir($dp)){
		my $p = $dir.'/'.$f;
		next if $f eq '.' || $f eq '..' || grep{$_ eq $p}@skip;
		push(@d, $p);
		push(@d,path_list($p,@skip)) if -d $p;
	}
	closedir($dp);
	@d;
}
#ディレクトリ再帰コピー (from,to,[上書きしないパス]) 引数は絶対パスで正規化すること
#ファイルでコピー先が無い場合: to全体をディレクトリとして作成
sub copy_path{
	my ($dir,$to,@skip) = @_;
	return 0 if !defined $dir || !defined $to;
	my $d = $dir;
	my $t = rreplace($to, '/');
	return 1 if !(-e$d)||(-d$d&&-f$t);
	if (-f $d){
		return 1 if grep{$_ eq $t} @skip;
		unless (-e $t){
			$t=dirname($t) if basename($d) eq basename($t);
			make_path($t) unless -e $t;
		}
		$t.='/'.basename($d) if -d$t;
		return copy($d,$t);
	}
	make_path($t) unless -d$t;
	opendir(my $dp, $d);
	while (my $i = readdir($dp)){
		if ($i ne '.' && $i ne '..'){
			my $f = $d.'/'.$i;
			my $o = $t.'/'.$i;
			next if grep {$_ eq $o} @skip;
			if (-d $f){
				return 0 if !copy_path($f,$o,@skip);
			} elsif (!copy($f,$o)){
				return 0;
			}
		}
	}
	closedir($dp);
	1;
}
#ファイル展開
sub EXTRACT_TYPE(){'/(\.tar\.gz|\.tar|\.gz|\.tgz|\.zip)$/i'}
sub file_extract{
	my $file = $_[0]//'';
	my $to = $_[1]//dirname($file);
	my $f = lc(basename($file));
	my $x = '';
	$x=substr($f,rindex($f,'.')+1) if index($f,'.')>-1;
	my $cd = getcwd();
	make_path($to) if !(-e $to);
	if (str_ends_with($f,'.tar.gz') || $x eq 'tgz' || $x eq 'tar'){
		return 0 if !module_exists('Archive::Tar');
		require Archive::Tar;
		my $a = Archive::Tar->new;
		$a->read($file) or return 0;
		chdir $to;
		$a->extract();
		chdir $cd;
		return 1;
	} elsif ($x eq 'gz'){
		return 0 if !module_exists('IO::Zlib');
		require IO::Zlib;
		$to=rreplace($to,'/').'/'.rreplace($f,'.gz') if -d$to;
		unlink($to) if -f$to;
		my $z = IO::Zlib->new;
		$z->open($file, 'rb') or return 0;
		open(my $fp, '>:raw', $to) or return 0;
		print $fp $_ while <$z>;
		close($fp);
		$z->close;
		return 1;
	} elsif ($x eq 'zip'){
		return 0 if !module_exists('IO::Uncompress::Unzip');
		require IO::Uncompress::Unzip;
		my $z = IO::Uncompress::Unzip->new($file) or return 0;
		$to = rreplace($to,'/');
		while ($z->nextStream){
			my $n = lreplace($z->getHeaderInfo->{Name}=~tr(\\)(/)r=~tr(//)(/)r,'/');
			my $d = $to.'/'.$n;
			next if !not_empty($n) || index($n,':')>-1 || index($n,'..')>-1 || $n=~m/\0/o;
			if (str_ends_with($n,'/')){
				make_path($d) if !(-e $d);
			} else {
				next if -l $d;
				my $p = dirname($d);
				make_path($p) if !(-e $p);
				open my $fp, '>:raw', $d or next;
				print $fp $_ while <$z>;
				close $fp;
			}
		}
		$z->close;
		return 1;
	}
	0;
}
#ファイル圧縮
sub file_compress{
	my ($file,$type,$to,@skip) = @_;
	return 0 if ($file//'')eq'' || ($type//'')eq'';
	$file = rreplace($file,'/');
	my $tp = lreplace($type,'.');
	my $t = ($to//'').'/'.basename($file);
	if (!$to){
		my @f = tempfile;
		return 0 if !$f[1] || !close($f[0]) || !rename($f[1],$f[1].'.'.$tp);
		$t = $f[1].'.'.$tp;
	} elsif (str_ends_with(lc $to, lc $tp)){
		my $d = dirname($to);
		make_path($d) if !(-e $to) && !(-e $d);
	} else {
		$t .= '.'.$tp;
		make_path($to) if !(-e $to);
	}
	my $cd = getcwd();
	if ($tp eq 'tar.gz'){
		return 0 if !module_exists('Archive::Tar');
		require Archive::Tar;
		my $a = Archive::Tar->new;
		if (-d $file){
			chdir $file;
			my @fl = map {lreplace(substr($_,length($file)),'/')} path_list($file,@skip);
			$a->add_files(@fl);
		} else {
			chdir dirname($file);
			$a->add_files(basename($file));
		}
		$a->write($t);
		$a->clear;
	} elsif ($tp eq 'zip'){
		return 0 if !module_exists('IO::Compress::Zip');
		require IO::Compress::Zip;
		my $z = IO::Compress::Zip->new($t) or return 0;
		if (-f $file){
			$z->newStream(Name=>basename($file));
			open my $fp, '<:raw', $file;
			$z->write($_) while <$fp>;
			close $fp;
		} else {
			foreach my $p(path_list($file,@skip)){
				next if -d $p;
				$z->newStream(Name=>lreplace(substr($p,length($file)),'/'));
				open my $fp, '<:raw', $p;
				$z->write($_) while <$fp>;
				close $fp;
			}
		}
		$z->close;
	} else {
		return 0;
	}
	if (!$to){
		header('content-type:'.mime_content_type($t));
		header('Content-Disposition:attachment;filename="'.basename($file).'.'.$tp.'"');
		header('Content-Length:'.(-s $t));
		readfile($t);
		unlink($t);
	}
	chdir $cd;
	1;
}
#ディレクトリ再帰削除
sub rmdir_all{
	my $dir = shift//'';
	return 0 if !(-d $dir);
	opendir(my $dp, $dir);
	while (my $d = readdir($dp)){
		if ($d ne'.' && $d ne'..'){
			my $f = $dir.'/'.$d;
			(-d $f)?rmdir_all($f):unlink($f);
		}
	}
	closedir($dp);
	rmdir($dir);
}
#設定ファイル
sub read_conf{
	my $file = shift//'';
	my %c = ();
	return %c if !(-f $file);
	open my $fp, '<', $file or return %c;
	while (my $i = <$fp>){
		$i = trim($i);
		my $e = index($i, '=');
		next if $e<1||$i=~m/^[;#\[]/o;
		my $k = trim(substr($i, 0, $e));
		my $v = trim(substr($i, $e +1));
		unless ($v =~ m/^\d+$/o){
			my $a = subrpos("'", "'", $v);
			my $b = subrpos('"', '"', $v);
			$v = (length($a)>length($b))?$a:$b;
		}
		$c{$k}=$v if $k;
	}
	close $fp;
	%c;
}
sub write_conf{
	my ($file,$key,$v,$sect) = @_;
	return 0 if !$file || !$key;
	my ($d,$l,$s) = (0,0,0);
	$sect='['.$sect.']'."\n" if $sect;
	my @t = ();
	$v='"'.lreplace(lreplace(rreplace(rreplace($v,'"'),"'"),'"'),"'").'"' if $v ne to_int($v);
	$v = $key.' = '.$v."\n";
	if (!(-e $file)){
		file_put_contents($file, $sect.$v."\n", LOCK_EX);
		return 1;
	}
	return 0 if !(-f $file);
	open my $fp, '<', $file;
	while (my $i = <$fp>){
		++$l;
		my $e = index($i, '=');
		if ($e<0||trim($i)=~m/^[;#\[]/o){
			push(@t, $i);
			$s=$l if $sect && $i eq $sect;
			next;
		}
		if (trim(substr($i,0,$e)) eq $key){
			push(@t, $v);
			++$d;
		} else {
			push(@t, $i);
		}
	}
	close $fp;
	if (!$d){
		if ($sect && $s){
			$t[$s-1] .= $v;
		} else {
			push(@t, $sect."\n".$v);
		}
	}
	file_put_contents($file, join('',@t), LOCK_EX);
	1;
}
#ハッシュ化
sub pass{
	my $p = shift//'';
	if (module_exists('Digest::SHA')){
		require Digest::SHA;
	} else {
		warn 'Digest::SHA is not installed.';
		$p = '';
	}
	return '' if $p eq'';
	Digest::SHA::sha256_hex($p);
}
#複数行コメントアウト除去
sub remove_comment_rows{
	my ($t,$s,$g) = (\$_[0]//'',$_[1]//'/*',$_[2]//'*/');
	my ($n,$m,$b,$e) = (length $s,length $g,-1,-1);
	while (($b=index($$t,$s))>-1&&($e=index($$t,$g,$b+$n))>-1){
		$$t = substr($$t,0,$b).substr($$t,$e+$m);
	}
	$$t;
}
#css軽量化
sub css_out{
	my $file = shift//'';
	my $r = '';
	return $r if $file eq '';
	if (-d $file){
		opendir(my $dp, $file);
		while (my $f=readdir($file)){
			$r.=file_get_contents($file.'/'.$f) if str_ends_with($f,'.css');
		}
		closedir($dp);
	} elsif (-f $file){
		$r = file_get_contents($file);
	}
	$r = row(remove_comment_rows($r));
	$r =~ s/(\s*)([,:;{}])(\s*)/$2/ogr;
}
#js軽量化
sub js_out{
	my ($file,$minify) = ($_[0]//'', $_[1]// 1);
	my $r = '';
	return $r if $file eq '';
	my $o = '#!option ';
	my @l = ();
	if (-d $file){
		opendir(my $dp, $file);
		while (my $f=readdir($file)){
			push(@l,$file.'/'.$f) if str_ends_with($f,'.js');
		}
		closedir($dp);
	} elsif (-f $file){
		push(@l, $file);
	}
	my $ls = '';
	foreach my $f(@l){
		my $j = file_get_contents($f);
		$minify=0 if subrpos($o,';',$j)eq'notminify';
		remove_comment_rows($j, $o, ';');
		if ($minify){
			my $p = subrpos('/*!','*/',$j);
			$ls.="/*!\n(This comment was moved to file header)".$p."*/\n" if $p ne '';
			remove_comment_rows($j);
			my $t = '';
			foreach my $i(split("\n",$j)){
				my $q = '';
				my $n = 0;
				my $p = '';
				foreach my $k(split(//,$i)){
					if ($q){
						$q='' if $q eq $k && $p ne '\\';
					} elsif (grep {$_ eq $k} ('"',"'")){
						$q = $k;
					} elsif (substr($i,$n,2)eq'//'){
						$i = substr($i, 0, $n);
						last;
					}
					$p = $k;
					++$n;
				}
				$t .= trim($i);
			}
			$r .= $t=~s/(\s*)([,={}()\[\]?!&<>:;*\/+-])(\s*)/$2/ogr;
		} else {
			$r .= $j;
		}
	}
	$ls.$r;
}
#全ての不可視文字はfalse
sub not_empty{(shift//'')=~s/[　\s\r\n\v\t]//ogr ne '';}
#連想配列の一括キー存在確認
sub list_isset{
	my ($dict, @keys) = @_;
	return 0 if !defined $dict || @keys<1 || ref $dict ne 'HASH';
	foreach my $k(@keys){
		return 0 if !exists($dict->{$k});
	}
	1;
}
#html互換md 置換に正規表現を使うのでPHP版と結果が異なる可能性があります
sub to_html{
	my $text = shift//'';
	return '' if $text eq '';
	remove_comment_rows($text,'<!--','-->');
	my %es = ('|',124,'《',12298,'》',12299,'*',42,'#',35,'"',34,"'",39,'`',96,'~',126,'\\',92);
	while (my ($k,$v) = each(%es)){
		$k = '\\'.$k;
		$text =~ s/\Q$k\E/&#$v;/g;
	}
	while ((my $p=subrpos('```','```',$text)) ne ''){
		my $t = $p=~s/\t/&#9;/ogr;
		$text =~ s/\Q```$p```\E/<pre><code>$t<\/code><\/pre>/g;
	}
	my @rows = split("\n", lf($text)=~s/\\\n//ogr);
	push(@rows,'') if $rows[-1];
	my $r = '';
	for (my ($ol,$ul,$j,$tbl,$col,$tba,$len)=(0,0,0,0,0,[],scalar@rows);$j < $len;++$j){
		my $chk = 0;
		my $pr = '';
		my $l = trim($rows[$j]);
		if (str_starts_with($l,'|') && str_ends_with($l,'|')){
			$l = substr($l,1,-1);
			if ($l =~ m/^[\s\|:-]+$/o){
				@$tba = map{m/:\s*$/o?m/^\s*:/o?'center':'right':'left'}split'\|',$l;
				next;
			}
			if (!$tbl){
				$col = 0;
				my @th = split('\|', $l);
				my $wd = length(join('',@th));
				$pr .= '<table><thead><tr>';
				foreach my $i(@th){
					++$col;
					$pr .= '<th width="'.sprintf('%.2f',100*length($i)/$wd).'%">'.trim($i).'</th>';
				}
				$pr .= '</tr></thead><tbody>';
			} else {
				$pr .= '<tr>';
				my @td = split('\|', $l);
				my $cs = $col-scalar@td;
				my $ls=pop@td if$cs;
				for (my $i = 0;$i < @td;++$i){
					my $a = $tba->[$i]//'left';
					$pr .= '<td align="'.$a.'" style="text-align:'.$a.';">'.trim($td[$i]).'</td>';
				}
				$pr.='<td colspan="'.$cs.'">'.trim($ls).'</td>' if $cs++;
				$pr .= '</tr>';
			}
			++$tbl;
			$chk = 1;
		}
		if (str_starts_with($l,'*') && substr_count($l,'*')%2){
			$pr.='<ul>' if !$ul;
			$pr .= '<li>'.trim(substr($l,index($l,'*')+1)).'</li>';
			++$ul;
			$chk = 2;
		}
		if ($l=~m/^\d+\./o && (my $i=to_int($l))>0){
			if ($tbl && substr($l,0,2)ne'<t'){
				$pr .= '</tbody></table>';
				$tbl = 0;
			}
			if ($i < $ol){
				$pr .= '</ol>';
				$ol = 0;
			}
			$pr.='<ol>' if !$ol;
			$pr .= '<li>'.trim($l=~s/^\d+\.//or).'</li>';
			++$ol;
			$chk = 3;
		}
		if ($chk!=1 && $tbl && !str_starts_with($l,'<t')){
			$r .= '</tbody></table>';
			$tbl = 0;
		}
		if ($chk!=2 && $ul){
			$r .= '</ul>';
			$ul = 0;
		}
		if ($chk!=3 && $ol){
			$r .= '</ol>';
			$ol = 0;
		}
		if ($chk){
			$r.= $pr;
			next;
		}
		if (str_starts_with($l,'#')){
			my $i;
			for($i=0;substr($l,$i,1)eq'#';++$i){}
			my $h = trim(substr($l,$i));
			my $d = subrpos('<!id ','>', $h);
			$d=' id="'.$d.'"' if $d ne'';
			$r .= '<h'.$i.$d.'>'.remove_comment_rows($h,'<!','>').'</h'.$i.'>';
			next;
		}
		if (str_starts_with($l,'<')){
			my $i = 0;
			foreach my $t('a','b','del','i','q','s','u'){
				if (substr($l,1,length($t)) eq $t){
					$i = 1;
					last;
				}
			}
			$r .= $i?"<p>$l</p>":$l;
		} elsif (str_starts_with($l,'`')){
			$r .= $l;
		} else {
			$r .= $l eq''?'<p><br></p>':"<p>$l</p>";
		}
	}
	my @bl = ('~~','del','**','b','`','code','*','i');
	for (my $j = 0;$j < @bl;$j+=2){
		my ($w,$t) = ($bl[$j],$bl[$j+1]);
		my $l = length($w);
		my $i = 0;
		my ($b,$a);
		while (($b=index($r,$w,$i))>-1 && ($a=index($r,$w,$b+$l))>-1){
			my $s = substr($r, 0, $b);
			my $c = substr($r, $b+$l, $a-$b-$l);
			my $g = substr($r, $a+$l);
			my $m = '<'.$t.'>'.$c.'</'.$t.'>';
			$r = $s.$m.$g;
			$i = $b+length($m);
		}
	}
	for (my $i=0;$i>-1&&(my $c=subrpos('|','》',substr($r,$i)))ne'';$i=index($r,'|',$i)){
		if ((my @l=split('《',$c)) == 2){
			my $t = '<ruby><rb>'.$l[0].'</rb><rt>'.$l[1].'</rt></ruby>';
			$r =~ s/\Q|$c》\E/$t/g;
			$i += length($t);
		} else {
			$i += length($c)+length('》');
		}
	}
	while ((my $p=subrpos('<over>','</over>',$r)) ne ''){
		if ((my $i=rindex($p,'<over>')) != -1){
			$p = substr($p, $i+6);
		}
		my @d = split('<>', $p, 2);
		my $t = '<span style="display:inline-flex;flex-direction:column;vertical-align:middle;text-align:center;"><span style="padding:0 .5em;">'.$d[0].'</span><span style="padding:1px .5em;border-top:solid 1px #111;" class="over">'.$d[1].'</span></span>';
		$r =~ s/<over>\Q$p\E<\/over>/$t/g;
	}
	while ((my $p=subrpos('<math>','</math>',$r)) ne ''){
		my $q = $p;
		$q =~ s/(_)(\w+)/<sub>$2<\/sub>/g;
		$q =~ s/(_)(\()([^)]+)(\))/<sub>$3<\/sub>/g;
		$q =~ s/(\^)(\w+)/<sup>$2<\/sup>/g;
		$q =~ s/(\^)(\()([^)]+)(\))/<sup>$3<\/sup>/g;
		$r =~ s/<math>\Q$p\E<\/math>/$q/g;
	}
	$r;
}
#まあまあ正確なIP
sub get_ip(){
	if ($ENV{'HTTP_X_FORWARDED_FOR'}){
		my @i = split(',', $ENV{'HTTP_X_FORWARDED_FOR'});
		return trim($i[0]);
	}
	foreach my $k('HTTP_CLIENT_IP','HTTP_X_REAL_IP'){
		return $ENV{$k} if $ENV{$k};
	}
	$ENV{'REMOTE_ADDR'};
}
#転送
sub exit_mv{
	header('Location:'.(shift//'./'));
	quit;
}
#GakuUra::__construct +パラメータ受け取り
sub GakuUra{
	binmode STDOUT;
	$| = 1;
	$/ = "\n";
	$url_param = urldecode($ENV{'QUERY_STRING'}//'');
	$referer = $ENV{'HTTP_REFERER'}//'';
	$domain = ($ENV{'HTTPS'}?'https://':'http://').($ENV{'HTTP_HOST'}//'');
	%_HEADERS = ('Content-Type','text/html;charset=UTF-8','Referrer-Policy','same-origin','Cache-Control','no-store, no-cache, must-revalidate','Pragma','no-cache');
	$here = $domain.($ENV{'REQUEST_URI'}//'');
	$canonical = $here=~s/&?SID=[^&]*//or=~s/\?&/?/or;
	$domain .= '/';
	_parse_str($url_param, \%_GET);
	_parse_str($ENV{'HTTP_COOKIE'}//'', \%_COOKIE, ';');
	$session_id = $_COOKIE{'SID'}//0;
	if ($ENV{'CONTENT_LENGTH'} && uc $ENV{'REQUEST_METHOD'}eq'POST'){
		my $content_l = min($ENV{'CONTENT_LENGTH'},POST_MAX_SIZE);
		my $c = $ENV{'CONTENT_TYPE'};
		if (str_starts_with(lc($c),'application/x-www-form-urlencoded')){
			my $b;
			read(STDIN, $b, $content_l);
			_parse_str($b, \%_POST);
		} elsif (str_starts_with(lc $c,'multipart/form-data')){
			_parse_mpf($c, $content_l);
		}
	}
	$d_root = realpath($_[0].'/../');
	$system_dir = $d_root.'/gaku-ura';
	$data_dir = $system_dir.'/data';
	$config_file = $system_dir.'/conf/gaku-ura.conf';
	%config = read_conf($config_file);
	# cgi専用設定:cgi.session_dir
	$session_dir = $config{'cgi.session_dir'}// '';
	$session_dir=$system_dir.'/session' if $session_dir eq '' || !(-d $session_dir && -x $session_dir && -w $session_dir);
	my $u = $config{'u_root'}//'';
	$u.='/' if !str_ends_with($u,'/');
	$u='/'.$u if !str_starts_with($u,'/');
	$u_root = $u;
	$doc_root = rreplace(rreplace($d_root.'/',$u),'/');
	return quit(http_response_code(403)) if ($config{'localhost'}// 0)&&!str_starts_with($domain,'http://localhost');
	mkdir($session_dir) unless -e $session_dir;
	unlink_by_date($session_dir, 3600*3);
	my $f = $session_dir.'/sess_'.($session_id//'');
	if ($session_id){
		my $s = file_get_contents($f);
		my $l = rindex($s, ';');
		my $p = 0;
		while ($p < $l){
			my $ki = index($s, '|s:', $p);
			my $k = substr($s, $p, $ki-$p);
			my $li = index($s, ':"', $ki+3);
			my $n = substr($s, $ki+3, $li-$ki-3);
			my $v = substr($s, $li+2, $n)=~s/\\"/"/ogr;
			$p = index($s, ';', $li+$n+2)+1;
			last if($ki<0||$li<0);
			$_SESSION{$k} = $v;
			$__OLD_SESSION__{$k} = $v;
			last if $p<0;
		}
	} else {
		while (!$session_id || -f $session_dir.'/sess_'.$session_id){
			$session_id = one_time_pass(26,32);
		}
	}
	setcookie('SID', $session_id, time()+3600*2400);
	$ld_json = {'@context','https://schema.org','@type','WebPage','url',$canonical,'author',{'@type','Person','name','unknown'},'image','/favicon.ico'};
	if (exists($config{'seo.author'}) && scalar(my @d=split(',',$config{'seo.author'}))>1){
		$ld_json->{'author'}->{'@type'} = trim($d[0]);
		$ld_json->{'author'}->{'name'} = trim($d[1]);
	}
	$ld_json->{'@type'}='WebSite' if $here eq $domain || $here.'/'eq$domain;
	if (($config{'header_strict'}//0) == 1){
		header('X-Frame-Options:SAMEORIGIN');
	}
	my $third = $_[1]//(to_int($config{'use_nonce'}//1)==0);
	$nonce = '';
	if (!$third){
		$nonce = one_time_pass(20, 30);
		header("Content-Security-Policy:connect-src 'self';object-src 'none';base-uri 'self';script-src 'nonce-".$nonce."' 'strict-dynamic' https:;");
	}
}
#ヘッダー content-type
sub content_type{
	my ($type,$c) = @_;
	$c='UTF-8' if !defined $c;
	my $a = index($type,'text/')==0?'charset='.$c:'';
	header('Content-Type:'.$type.';'.$a);
}
#htmlやmdの変数展開をエスケープする用 通常のhtmlエスケープはこれではなくh関数を使用
sub GakuUraH{
	($_[0]//'')=~s/\Q{\E/&#123;/ogr=~s/\Q}\E/&#125;/ogr;
}
#ファイル同時アクセス防止 ($label):void
sub file_lock{
	my $label = shift//'_';
	my $s = $system_dir.'/flock';
	mkdir($s) if !(-d $s);
	my $f = $s.'/.'.$label;
	for (;-f $f;unlink_by_date($s,60)){
		sleep(1);
	}
	file_put_contents($f,'',LOCK_EX);
}
sub file_unlock{
	my $label = shift//'';
	my $f = $system_dir.'/flock/.'.$label;
	unlink($f) if -f $f;
}
#ライブラリのinclude
sub include_lib{
	my ($code,$mode) = @_;
	return 0 if !defined $mode;
	my @a = ();
	while ((my $p = subrpos('#!include ',';',$code))ne''){
		my $i = lreplace(trim($p),'\\');
		my $m = '';
		my $r = '';
		my $f = _path($data_dir,$i);
		$m='css' if str_ends_with($i,'.css');
		$m='js' if str_ends_with($i,'.js');
		if ($m && !str_starts_with($i,'/')){
			$f = _path($data_dir.'/default/lib/'.$m.'/',$i);
		} elsif (str_starts_with($i,'/')){
			$f = $d_root.$i;
		}
		if ($m && !(grep {$_ eq $f} @a)){
			if ($m eq 'js'){
				$r = js_out($f);
			} elsif ($m eq 'css'){
				$r = css_out($f);
			}
			push(@a, $f);
		} elsif (!$m){
			if (str_ends_with($i,'.json')){
				$r = js_out($f);
			} else {
				$r = file_get_contents($f);
			}
		}
		$code =~ s/\Q#!include $p;\E/$r/g;
	}
	my %rc = ('GAKU_URA_VERSION',GAKU_URA_VERSION,'EXTRACT_TYPE',EXTRACT_TYPE);
	while (my ($k,$v) = each(%rc)){
		$code =~ s/\Q{$k}\E/$v/g;
	}
	return $code if $mode ne 'css';
	my $l = '';
	my $p = sub{$l.=shift;return'';};
	$code =~ s/(\@import [^;]*;)/$p->($1)/eg;
	$l.$code;
}
#タイトル,説明,bodyタグの中身,[cssファイル,jsファイル,クロール可否,共通css使うか,jsの軽量化,雛形のhtml]
sub html{
	my ($ti,$su,$co,$cs,$js,$ro,$c_d,$mf,$ht) = ($_[0]//'',$_[1]//'',$_[2]//'',$_[3]//'',$_[4]//'',$_[5]// 0,$_[6]// 1,$_[7]// 1,$_[8]//'default/default.html');
	my $h = '';
	if (str_starts_with($co,'<!DOCTYPE html')){
		$h = $co=~s/\Q{CONTENT}\E//ogr;
	} else {
		my $f = $data_dir.'/'.$ht;
		return 1 if !(-f $f);
		$h = file_get_contents($f);
	}
	remove_comment_rows($h, '<!--','-->');
	remove_comment_rows($ti, '<','>');
	remove_comment_rows($su, '<','>');
	remove_comment_rows($h,'<script ','</script>') if !$js;
	my %r = (
	'CSS_URL',$u_root.'css/?','JS_URL',$u_root.'js/?',
	'NONCE',$nonce,'DESCRIPTION',GakuUraH(($ro&&not_empty($su))?$su:'?'),'TITLE',GakuUraH($ti),
	'CONTENT',GakuUraH($co),'SITE_TITLE',GakuUraH($config{'title'}//'?'),'U_ROOT',$u_root,'GAKU_URA_VERSION',GAKU_URA_VERSION);
	if ($here ne $canonical){
		$h =~ s/(<\/head>)/<link rel="canonical" href="$canonical">$1/;
		$ro = 0;
	}
	$h=~s/(<ti)/<meta name="robots" content="noindex"><ti/o if !$ro;
	if (index($h,'{CSS}') > -1){
		$r{'CSS'} = include_lib(($c_d?css_out($data_dir.'/default/default.css'):'').css_out($cs),'css');
	} elsif (-e $cs){
		$r{'CSS_URL'} .= lreplace(realpath($cs),$data_dir).($c_d?'':'&STANDALONE');
	}
	if (index($h,'{JS}') > -1){
		$r{'JS'} .= include_lib(js_out($js,$mf),'js');
	} elsif (-e $js){
		$r{'JS_URL'} .= lreplace(realpath($js),$data_dir).($mf?'':'&NOTMINIFY');
	}
	while (my ($k,$v) = each(%r)){
		$h =~ s/\Q{$k}\E/$v/g;
	}
	if ($ro && ($config{'seo.enable_ld_json'}// 0)==1){
		if ($ld_json->{'@type'} ne 'Person'){
			$ld_json->{'name'} = $r{'SITE_TITLE'};
			$ld_json->{'headline'} = $r{'TITLE'}.$r{'SITE_TITLE'};
		}
		$ld_json->{'description'} = $su;
		my $j = json_encode($ld_json, JSON_UNESCAPED_UNICODE);
		$h =~ s/(<\/body>)/<script type="application\/ld+json">$j<\/script>$1/;
	}
	echo(row($h=~tr/\t//dr)."\n");
	0;
}
#data_dir以下フォルダ名,html・mdファイル名,ファイル中の「{変数}」対応表,クロール可否
#(string,string,ref<hash>,int):int
sub htmlf{
	my ($pn,$fn,$r,$rb) = ($_[0]//'home',$_[1],$_[2]//{},$_[3]//0);
	my $pr = $data_dir.'/'.$pn;
	$fn = basename($fn//'index');
	return -1 if index($fn,'::')>-1 && index($fn,'.')>-1;
	my $h = $pr.'/html/'.($fn=~s/::/\//ogr=~s/(:)|(\/\/)//ogr);
	$h.=(-f ($h.'.md'))?'.md':'.html' if index($fn,'.')==-1;
	return -1 if !(-f $h);
	my $c = file_get_contents($h);
	$c=to_html($c) if str_ends_with($h,'.md');
	remove_comment_rows($c, '<!--','-->');
	my %src = ('js','', 'css',$pr.'/css/index.css');
	my $rp = sub{
		my $p = shift;
		$p = trim($p);
		foreach my $i('js','css'){
			if (str_ends_with($p, '.'.$i)){
				if (str_starts_with($p,'/')){
					$src{$i} = $d_root.$p;
				} elsif (-d $pr.'/'.$i){
					$src{$i} = $pr.'/'.$i.'/'.$p;
				} elsif (-e $pr.'/'.lreplace($p,'../')){
					$src{$i} = $pr.'/'.lreplace($p,'../');
				}
				return '';
			}
		}
		if (str_starts_with($p,'/')){
			my $c = file_get_contents($d_root.$p);
			$c=to_html($c) if str_ends_with($p,'.md');
			return $c;
		} elsif (str_ends_with($p,'.html')){
			return file_get_contents($pr.'/html/'.$p);
		} elsif (str_ends_with($p,'.md')){
			return to_html(file_get_contents($pr.'/html/'.$p));
		} else {
			return file_get_contents($pr.'/'.$p);
		}
		'';
	};
	$c =~ s/(\Q<!include \E)([^>]*)(>)/$rp->($2)/eg;
	if (ref $r eq 'HASH'){
		while (my ($k,$v) = each(%$r)){
			$v = GakuUraH($v);
			$c =~ s/\Q{$k}\E/$v/g;
		}
	}
	my %s = ('top_page',0,'title',GakuUraH(innerHTML('h1',$c)),'description',GakuUraH(innerHTML('p',$c)),'robots',$rb,'css_default_only',0,'css_standalone',0,'js_minify',1,'template',undef);
	my $ro = sub{
		my @r = split(' ', $_[0]);
		$s{$r[0]} = lreplace($_[0], $r[0].' ');
		'';
	};
	$c =~ s/(\Q<!option \E)([^>]*)(>)/$ro->($2)/eg;
	$s{'title'} .= '-';
	$src{'css'}='' if $s{'css_default_only'};
	$s{'title'}='' if $s{'top_page'};
	html($s{'title'},$s{'description'},$c,$src{'css'},$src{'js'}, $s{'robots'},!$s{'css_standalone'},$s{'js_minify'},$s{'template'});
}
sub not_found{
	my ($is404,$reason) = ($_[0]// 0,$_[1]//'');
	$reason='アクセス拒否または無効なURLです。' if $reason eq '';
	my $h = $u_root;
	my $u = urldecode($ENV{'REQUEST_URI'}//'');
	my $f = $d_root.$u;
	chmod(0745,$f) if $is404&&-f$f&&str_starts_with(get($f,1),'#!');
	http_response_code(404) if $is404;
	foreach my $m(split(' ',$config{'error.moved_list'}//'')){
		my $e = index($m,'=>');
		my $k = trim(substr($m,0,$e));
		if ($e>0 && $k && $u eq $k){
			$h = trim(substr($m, $e +2));
			last;
		}
	}
	my %r = ('HERE',$here,'GAKU_URA_VERSION',GAKU_URA_VERSION,'PERHAPS',$h,'REASON',$reason);
	return quit(htmlf('404',undef,\%r));
}
sub set_csrf_token{
	my ($name,$l,$r) = @_;
	return 0 if !defined $name;
	my $t = one_time_pass($l //32, $r //64);
	$_SESSION{'csrf_token__'.$name} = join("'",($t,$here));
	$t;
}
#nameはsetとcheckで同じ文字列にする
sub check_csrf_token{
	my @d = split("'", $_SESSION{'csrf_token__'.($_[0]//'')}//'');
	my $a = index($d[1]//'', '://');
	my $b = index($referer, '://');
	$_SESSION{'csrf_token__'.$_[0]}='' if $_[0] && $_SESSION{'csrf_token__'.$_[0]};
	$_[0]&&$_[1]&&$d[0]eq$_[1]&&(!$_[2]||($a>0&&$b>0&&substr($d[1],$a+3)eq substr($referer,$b+3)//''));
}
sub form_die(){quit(htmlf('404','form_die',[]))}
sub html_mail{
	my ($to,$title,$msg,@headers) = @_;#:bool
	return 0 unless $to && $title && $msg;
	my $f = $data_dir.'/default/mail.html';
	return 0 unless -f $f;
	my $h = file_get_contents($f);
	my ($from,$passwd,$smtp) = ($config{'mail.user'}//'',$config{'mail.passwd'}//'',$config{'mail.smtp'}//'');
	if (!$from || !$passwd || !$smtp){
		$from = $config{'mail.addr'}//0;
		$from=(getpwuid($<)//'unknown').'@'.hostname() if !$from;
		$smtp = 'localhost';
	}
	my @head;
	push(@head,'Content-Type: text/html; charset=UTF-8');
	push(@head,'Content-Transfer-Encoding: 8bit');
	push(@head,'From: '.$from);
	push(@head,'To: '.$to);
	push(@head,'Subject: =?UTF-8?B?'.base64_encode($title).'?=');
	push(@head,'Reply-To: '.$from);
	push(@head,'MIME-Version: 1.0');
	push(@head,'Content-type: text/html; charset=utf-8');
	push(@head,'X-Mailer: gaku-ura'. GAKU_URA_VERSION);
	if (@headers){
		foreach (@headers){
			push(@head,$_);
		}
	}
	my %r = ('TITLE',$title,'MESSAGE',$msg,'SITE_TITLE',$config{'title'}//'?','DOMAIN',$domain);
	while (my($k,$v) = each(%r)){
		$v = GakuUraH($v);
		$h =~ s/\Q{$k}\E/$v/g;
	}
	$h = lf($h=~s/\n/\r\n/ogr);
	my $s = Net::SMTP->new($smtp,Port=>587,Timeout=>24) or return 0;
	if ($passwd){
		$s->auth($from,$passwd) or return 0;
	}
	$s->mail($from) or return 0;
	$s->to($to) or return 0;
	$s->data() or return 0;
	foreach (@head){
		$s->datasend($_."\r\n");
	}
	$s->datasend("\r\n");
	$s->datasend($h);
	$s->dataend() or return 0;
	$s->quit();
	1;
}
#学裏ライブラリの上書き展開
sub upgrade{
	my ($tar_gz,$reduced) = ($_[0]//'',\$_[1]);
	return 1 if !(-f $tar_gz);
	my $l = 'gaku-ura_upgrade';
	file_lock($l);
	my $m = $system_dir.'/tmp';
	my $t = $m.'/g/';
	my $b = $m.'/b/';
	my @u = ();
	my @ub = ();
	foreach my $i(UPGRADE_IGNORE,split(',',$config{'upgrade.ignore'}//'')){
		push(@u,$d_root.'/'.$i);
		push(@ub,$b.$i);
	}
	rmdir_all($m) if -d $m;
	make_path($b);
	foreach my $f(GAKU_URA_FILES){
		my $i = $d_root.'/'.$f;
		$f=rreplace($f,basename($f)) if -f $i;
		copy_path($i, $b.$f, @ub);
	}
	my $a = $m.'/upgrade.tar.gz';
	copy($tar_gz, $a);
	if (!file_extract($a,$t) || !(-d $t.'gaku-ura')){
		file_unlock($l);
		return 2;
	}
	my $r = 0;
	foreach my $f(GAKU_URA_FILES){
		my $s = $t.$f;
		my $o = $d_root.'/'.$f;
		if (!(-e $s)){
			$r = 3;
			push(@$$reduced,$f) if ref $$reduced eq 'ARRAY';
			next;
		}
		if (!copy_path($s,$o,@u)){
			copy_path($b, $d_root, @u);
			file_unlock($l);
			return 4;
		}
	}
	rmdir_all($m);
	file_unlock($l);
	foreach my $p(path_list($d_root)){
		chmod(0745,$p) if !str_starts_with($p,$system_dir)&&grep{str_ends_with($p,'.'.$_)}('pl','py','cgi','fcgi');
	}
	$r;
}
sub clean_request(){
	_send_header;
	if ($session_id && $session_dir && grep{!exists$_SESSION{$_}||!exists$__OLD_SESSION__{$_}||$_SESSION{$_}ne$__OLD_SESSION__{$_}}array_unique(keys%_SESSION,keys%__OLD_SESSION__)){
		my $s = '';
		while (my ($k,$v) = each(%_SESSION)){
			$s.=($k=~tr/|; "'//dr).'|s:'.length($v//'').':"'.(($v//'')=~s/"/\\"/ogr).'";' if $k;
		}
		file_put_contents($session_dir.'/sess_'.$session_id, $s, LOCK_EX);
	}
	foreach (@__TEMP_FILES__){
		if ($_->[0]){
			close $_->[0];
			unlink $_->[1] if -f $_->[1];
		}
	}
	%_GET=();
	%_POST=();
	%_FILES=();
	%_COOKIE=();
	%_SESSION=();
	%_HEADERS=();
	@__TEMP_FILES__=();
	$d_root='';
	$u_root='';
	$doc_root='';
	$data_dir='';
	$nonce='';
	$config_file='';
	%config=();
	$here='';
	$url_param='';
	$domain='';
	$referer='';
	$canonical='';
	$ld_json={};
	$system_dir='';
	$session_id='';
	$session_dir='';
	$EXITED = 0;
}
sub gMain{
	my $pkg = caller(0);
	my $pf = 0;
	if ($pkg eq 'main'){
		die 'main::main is not defined!' if not defined &main::main;
	} else {
		warn 'GakuUra: not called by main';
		if (not defined &{"$pkg\::main"}){
			die "$pkg\::main is not defined!";
		}
		$pf = 1;
	}
	my $c = 1;
	if ($ENV{'FCGI_ROLE'} || module_exists('FCGI')){
		require FCGI;
		my $q = FCGI::Request();
		if ($q->IsFastCGI){
			$c = 0;
			while ($q->Accept() >= 0){
				if ($pf){
					no strict 'refs';
					&{"$pkg\::main"}(@_);
				} else {
					main::main(@_);
				}
				clean_request;
				$q->Finish();
			}
		}
	}
	if ($pf){
		no strict 'refs';
		&{"$pkg\::main"}(@_);
	} else {
		main::main(@_);
	}
}
END{
	clean_request;
}
1;
__END__
