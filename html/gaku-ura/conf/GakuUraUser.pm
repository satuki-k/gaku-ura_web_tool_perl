#ユーザー登録や変更・取得等の機能
#パスワードや登録フォーム向け機能も
package GakuUraUser;
BEGIN{push@INC,'./' if !defined &GAKU_URA_VERSION}
use strict;
use warnings;
use GakuUra;
our @EXPORT = (
	'PASSWORD_DEFAULT','PASSWORD_BCRYPT','PASSWORD_ARGON2I',
	'PASSWORD_ARGON2ID','PASSWORD_ALGOS','filter_mail',
	'password_hash','password_verify','GakuUraUserH');
sub PASSWORD_DEFAULT(){0}#bcrypt
sub PASSWORD_BCRYPT(){1}
sub PASSWORD_ARGON2I(){2}
sub PASSWORD_ARGON2ID(){3}
sub PASSWORD_ALGOS(){('2y','argon2id','argon2i')}
our ($SKEY_ID,$SKEY_PASSWD,$SKEY_NAME,$SKEY_MAIL,$SKEY_FROM,$TABLE_NAME,$MESSAGE_LABEL) = ('gaku-ura_login:id','galu-ura_login:passwd','gaku-ura_login:name','gaku-ura_login:mail','gaku-ura_login:from','user_list','gaku-ura_message_');
our ($user_dir,$user_list_file,$message_dir,$mail_dir,@user_list_keys,%own_dir,$admin_revel,$is_auth_mail);
sub filter_mail{
	($_[0]//'')=~m/^([a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,})$/oi;
	$1//'';
}
#($password,int algorithm):string
sub password_hash{
	my ($p,$a) = @_;
	$a = to_int($a);
	$p = encode('UTF-8', $p);
	if ($a == PASSWORD_DEFAULT){
		foreach ('Bcrypt','Argon2'){
			my $i = 'Crypt::'.$_;
			if (module_exists($i)){
				if ($_ eq 'Bcrypt'){
					require Crypt::Bcrypt;
					return Crypt::Bcrypt::bcrypt($p, '2y', 12, one_time_pass(16,16));
				} elsif ($_ eq 'Argon2'){
					require Crypt::Argon2;
					return Crypt::Argon2::argon2id_pass($p, one_time_pass(16,21), 4, '64M', 1, 60);
				}
			}
		}
		$p = substr($p, 0, 72);
		my $c = crypt($p, '$2y$12'.base64_encode(one_time_pass(16,16),GakuUra::B64_B,0));
		return $c if $c=~m/^\$2y\$12\$/o && length($c)>10;
		return '' if $^O eq 'MSWin32';
		foreach my $m('php','php8','php8.5','php8.4','php8.3','php8.2'){
			next unless shell_exec('if command -v '.$m.' >/dev/null 2>&1; then'."\necho 1\nfi");
			my $c = shell_exec($m,'-r','echo password_hash(\''.($p=~s/'/\\'/ogr).'\',PASSWORD_BCRYPT);');
			if ($c && $c=~m/^\$2y\$[0-9]+\$/o){
				warn 'fallback: Crypt::Bbcrypt -> '.$m;
				return $c;
			}
		}
		warn 'password_hash: There are no module or command to crypt!';
	}
	if ($a == PASSWORD_BCRYPT && module_exists('Crypt::Bcrypt')){
		require Crypt::Bcrypt;
		return Crypt::Bcrypt::bcrypt($p, '2y', 12, one_time_pass(16,16));
	} elsif (($a==PASSWORD_ARGON2I||$a==PASSWORD_ARGON2ID)&&module_exists('Crypt::Argon2')){
		require Crypt::Argon2;
		return Crypt::Argon2::argon2i_pass($p,one_time_pass(16,21),4,'64M',1,60) if $a==PASSWORD_ARGON2I;
		return Crypt::Argon2::argon2id_pass($p,one_time_pass(16,21),4,'64M',1,60) if $a==PASSWORD_ARGON2ID;
	}
	warn 'password_hash: password did not hashed!';
	'';
}
sub password_verify{
	my ($s,$h) = @_;
	return 0 if ($s//'')eq''||($s//'')eq'';
	my $a = substr($h, 1, index($h,'$',1)-1);
	return 0 if $a!~m/^[a-z0-9]+$/oig;
	if (($a eq '2y' || $a eq '2b') && module_exists('Crypt::Bcrypt')){
		require Crypt::Bcrypt;
		return Crypt::Bcrypt::bcrypt_check($s, $h);
	} elsif (($a eq 'argon2i' || $a eq 'argon2id') && module_exists('Crypt::Argon2')){
		require Crypt::Argon2;
		return Crypt::Argon2::argon2i_verify($h,$s) if $a eq 'argon2i';
		return Crypt::Argon2::argon2id_verify($h,$s) if $a eq 'argon2id';
	}
	$s =~ s/'/\\'/og;
	$h =~ s/'/\\'/og;
	foreach my $m('php','php8','php8.5','php8.4','php8.3','php8.2'){
		next unless shell_exec('if command -v '.$m.' >/dev/null 2>&1; then'."\necho 1\nfi");
		next if shell_exec($m,'-r','echo (int)in_array(\''.$a.'\',password_algos(),true);') ne '1';
		my $c = shell_exec($m,'-r','echo (int)password_verify(\''.$s.'\',\''.$h.'\');');
		if ($c eq '0' || $c eq '1'){
			warn 'fallback: Crypt::Bbcrypt -> '.$m;
			return $c eq '1';
		}
	}
	0;
}
sub GakuUraUser{
	return GakuUra::not_found(0,'disabled') if to_int($GakuUra::config{'login.enable'}// 0)==0;
	my @d = split(' ', $GakuUra::config{'login.dir'}//'');
	for (my $i = 0;$i < 5;++$i){
		my $j = $GakuUra::config{'login.dir'.$i}//$d[$i]//'';
		$j.='/' if $j!~m/\/$/o;
		$j='/'.$j if index($j,'/')!=0;
		$own_dir{$i} = $j;
	}
	$admin_revel = to_int($GakuUra::config{'login.admin_revel'}// 3);
	$user_dir = $GakuUra::data_dir.'/users';
	$mail_dir = $user_dir.'/mail';
	$message_dir = $user_dir.'/message';
	$is_auth_mail = to_int($GakuUra::config{'mail.allow'}// 0)&&to_int($GakuUra::config{'mail.auth'}// 0);
	$user_list_file = $user_dir.'/'.$TABLE_NAME.'.tsv';
	@user_list_keys = ('id','name','mail','passwd','admin','profile','enable');
	mkdir($message_dir) unless -e$message_dir;
	mkdir($mail_dir) unless -e$mail_dir;
	my @rows = get_rows($user_list_file, 1);
	if (@rows && @rows>1){
		my @f = split("\t", $rows[0]);
		foreach my $k(@user_list_keys){
			return not_found(0,'Col "'.$k.'" is not in "user_list.tsv".') unless grep {$_ eq $k} @f;
		}
		@user_list_keys = @f;
	} else {
		file_put_contents($user_list_file, join("\t",@user_list_keys)."\n", LOCK_EX);
	}
}
#区切り文字エスケープ
sub GakuUraUserH{($_[0]//'')=~s/\t//ogr;}
#ユーザー情報の単純配列を、ユーザー一覧ファイルの1行目をキーにした連想配列に変換
sub user_data_convert{
	my %d = ();
	my $l = @user_list_keys;
	for (my $i=0;$i<$l;++$i){
		$d{$user_list_keys[$i]}=$_[$i]//'';
	}
	my @a = split(' ', $d{'admin'});
	$a[0] = to_int($a[0]);
	$d{'admin'} = $a[0];
	$d{'group'} = \@a;
	%d;
}
sub login_check{
	my %r = ('result',0);
	my @m = ($SKEY_ID,$SKEY_NAME,$SKEY_PASSWD);
	my @s = ();
	if (list_isset(\%_SESSION,@m) && to_int($_SESSION{$m[0]})>0){
		foreach my $i(@m){
			push(@s,$_SESSION{$i});
		}
		$s[0] = to_int($s[0]);
		my $l = get($user_list_file, $s[0]+1);
		if ($l){
			my %u = user_data_convert(split("\t", $l));
			foreach my $i('id','enable'){
				$u{$i} = to_int($u{$i});
			}
			if ($u{'enable'} && $u{'id'}==$s[0] && $u{'name'}eq$s[1] && $u{'passwd'}eq$s[2]){
				$r{'result'} = 1;
				foreach my $g(@{$u{'group'}}){
					my $j = $GakuUra::config{'login.dir.'.$g}//'';
					if ($j ne ''){
						$j.='/' if !str_ends_with($j,'/');
						$j='/'.$j if !str_starts_with($j,'/');
						$own_dir{$g} = $j;
					}
				}
				$u{'own_dir'} = $own_dir{$u{'group'}->[0]};
				$u{'own_dir'}=$own_dir{$u{'group'}->[1]}//$u{'own_dir'} if $u{'group'}->[1];
				$u{'own_path'} = realpath(GakuUra::_path($GakuUra::d_root,$u{'own_dir'}));
				$r{'user_data'} = \%u;
			}
		}
	}
	if (!$r{'result'} && index($ENV{'REQUEST_URI'}//'','/login/')==-1){
		$_SESSION{$SKEY_FROM} = $ENV{'REQUEST_URI'};#ログイン後復帰する用
	}
	%r;
}
sub user_exists{
	my $n = row(GakuUraUserH($_[0]//''));
	my $m = filter_mail($_[1]//'');
	my $i = 0;
	foreach my $l(get_rows($user_list_file,2)){
		++$i;
		my %d = user_data_convert(split("\t", $l));
		if (to_int($d{'enable'}) == 1){
			return $i if $n ne''&&$d{'name'}eq$n;
			return $i if $m ne''&&$d{'mail'}eq$m;
		}
	}
	0;
}
#idが0なら新規登録になる リファレンス渡し
sub change_user_data{
	my $user_data = shift;
	return -1 unless defined $user_data;
	my $id = to_int($user_data->{'id'}// 0);
	$user_data->{'mail'} = filter_mail($user_data->{'mail'}//'');
	return 1 if !not_empty($user_data->{'name'}//'');
	return 2 if length($user_data->{'name'})>32;
	return 3 if $id<1&&user_exists($user_data->{'name'},$user_data->{'mail'});
	return 4 if subrpos('$','$',$user_data->{'passwd'}) eq '';
	$user_data->{'admin'} = max(to_int($user_data->{'admin'}// 0), 0);
	$user_data->{'enable'} = to_int($user_data->{'enable'}// 1);
	my $sm = rreplace(lreplace($GakuUra::config{'school.mail'}//'','/'),'/');
	my $sg = $GakuUra::config{'school.group'}//'';
	my $sa = $GakuUra::config{'school.admin_revel'}//'';
	if ($sm && ($sg||$sa) && $user_data->{'mail'}=~m/$sm/o){
		if ($sa && $id<1){
			my @g = @{$user_data->{'group'}};
			$user_data->{'admin'} = to_int($sa);
			$user_data->{'group'} = [to_int($sa),@g[1 ... $#g]];
		}
		if ($sg){
			$user_data->{'admin'} .= ' '.$sg;
			$user_data->{'group'} = [@{$user_data->{'group'}}, $sg];
		}
	}
	GakuUra::file_lock($TABLE_NAME);
	my @rows = get_rows($user_list_file, 1);
	$user_data->{'admin'}=join(' ',array_unique(@{$user_data->{'group'}})) if $id>0&&exists $user_data->{'group'};
	my $row = '';
	foreach my $k(@user_list_keys){
		$row.=trim(GakuUraUserH($user_data->{$k})) if exists $user_data->{$k};
		$row .= "\t";
	}
	$row = row($row)=~s/\t$//or;
	if ($id < 1){
		my @d = split("\t", $row);
		my @l = split("\t", $rows[@rows-1]);
		my $i = array_search('id', @user_list_keys);
		$l[$i]=0 if($l[$i]eq'id');
		$d[$i] = to_int($l[$i]) +1;
		file_put_contents($user_list_file, join("\t",@d)."\n", FILE_APPEND|LOCK_EX);
		$_SESSION{$SKEY_ID} = $d[$i];
		$_SESSION{$SKEY_NAME} = $user_data->{'name'};
		$_SESSION{$SKEY_PASSWD} = $user_data->{'passwd'};
	} else {
		my $l = get($user_list_file, $id+1);
		if ($l ne $row){
			$rows[$id] = $row;
			file_put_contents($user_list_file, join("\n",@rows)."\n", LOCK_EX);
		}
	}
	GakuUra::file_unlock($TABLE_NAME);
	0;
}
#ファイル権限確認
sub permitted{
	return 0 unless $_[0]&&$_[1]&&$_[0]ne'';
	my ($file,$user_data,$write,$download) = ($_[0],$_[1],$_[2]// 0,$_[3]// 0);
	return 0 if(
		!str_starts_with($file,$user_data->{'own_path'})||
		$admin_revel>$user_data->{'admin'}||
		(
			(
				str_starts_with($file,$user_dir.'/'.$TABLE_NAME)||
				str_starts_with($file,$message_dir)||
				str_starts_with($file,$mail_dir)||
				str_starts_with($file,$GakuUra::session_dir)||
				(str_starts_with($file,$user_dir)&&str_ends_with($file,'.log'))||
				$file eq $GakuUra::config_file
			)
			&&$user_data->{'admin'}<4
		)
	);
	if (($GakuUra::config{'login.admin_block'}// 0)>=$user_data->{'admin'}){
		return 0 if(($GakuUra::config{'login.block_readonly'}// 0)&&$write)||($download&&($GakuUra::config{'login.block_dir_download'}// 0));
		foreach my $i(split(' ',$GakuUra::config{'login.deny_ftype'}//'')){
			return 0 if $file=~m/\Q$i\E$/;
		}
		if ($write&&!(-d$file)){
			my $o = 1;
			foreach my $i(split(' ',lc($GakuUra::config{'login.allow_ftype'}//''))){
				if ($file=~m/\Q$i\E$/){
					$o = 0;
					last;
				}
			}
			return 0 if $o;
		}
	}
	1;
}
#message
sub _write_msg{
	my ($lb,$row) = @_;
	my $file = $message_dir.'/'.$lb.'.tsv';
	$lb = $MESSAGE_LABEL.$lb;
	GakuUra::file_lock($lb);
	eval{
		my $old = '';
		if (-f $file){
			$old = file_get_contents($file);
			$row = ((split("\t",get($file,1)))[0]+1)."\t".$row;
		} else {
			$row = "1\t".$row;
		}
		file_put_contents($file, $row.$old, LOCK_EX);
	};
	if ($@){
		GakuUra::file_unlock($lb);
		return 0;
	}
	GakuUra::file_unlock($lb);
	1;
}
sub send_message{
	my ($to,$msg,$from) = @_;
	return 0 if ($msg//'')eq'' || !$from;
	my $row = row(join("\t",($from,time(),GakuUraUserH($msg))))."\n";
	return _write_msg('1',$row)?0:1 if ($to//'')eq'';
	my $snd = user_exists($to);
	$snd=user_exists('',$to) if !$snd;
	return -1 if !$snd;
	my $row2 = row(join("\t",($from,time(),'<span class="send_copy">[To:'.$to.']</span>(送信済み)<br>'.GakuUraUserH($msg))))."\n";
	(_write_msg('to_'.$snd,$row)&&($snd==$from||_write_msg('to_'.$from,$row2)))?0:1;
}
sub delete_message{
	my ($msg_label,$eid,$uid) = ($_[0]//'',$_[1]// 0,$_[2]// 0);
	my $message_file = $message_dir.'/'.$msg_label.'.tsv';
	return -1 unless -f$message_file;
	my $lb = $MESSAGE_LABEL.$msg_label;
	GakuUra::file_lock($lb);
	my @rows = get_rows($message_file, 1);
	my $lid = bisect_search(\@rows, scalar@rows, $eid, 1);
	if (
		$lid == -1 ||
		(index($msg_label,'to_')==0 && $msg_label ne 'to_'.$uid) ||
		(index($msg_label,'to_')!=0 && to_int((split("\t",$rows[$lid]))[1])!=$uid)
	){
		GakuUra::file_unlock($lb);
		return 1;
	}
	$rows[$lid] = '';
	my $new_rows = join("\n", grep{$_ ne ''}@rows);
	if ($new_rows eq ''){
		unlink($message_file);
	} else {
		file_put_contents($message_file, $new_rows, LOCK_EX);
	}
	GakuUra::file_unlock($lb);
	0;
}
sub log_report{
	my ($label,$user_data) = @_;
	my $f = $user_dir.'/'.$label.'.log';
	rename($f,$f.date('Y-m-d-H-i.log')) if -f$f && -s$f>1024*10;
	my @msg = (date('Y-m/d H:i'), get_ip(), $user_data->{'id'}//'0', $user_data->{'name'}//'unknown', $GakuUra::here);
	while (my ($k,$v) = each(%_POST)){
		push(@msg,$k.'='.$v) if index($k,'pass')==-1;
	}
	file_put_contents($f, join("\t",@msg)."\n", FILE_APPEND|LOCK_EX);
}
1;
__END__
