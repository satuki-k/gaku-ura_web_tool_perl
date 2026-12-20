use GakuUra;
use GakuUraUser;
use GakuUraSQL;
sub up_to{lreplace(dirname($_[0]//''),'.');}
sub file_perm{substr(sprintf('%o',(lstat($_[0]))[2]),-3);}
sub fsz{
	my $s = -s $_[0];
	my $k = 0;
	foreach my $v('','K','M','G','T'){
		my $b = sprintf('%.2f',$s/1024**$k);
		return ($b=~s/0$//ogr).$v.'B' if $b<1000;
		++$k;
	}
	$s;
}
sub mkurl{
	my $u = '';
	if (str_starts_with($_[0],$GakuUra::doc_root)){
		$u = lreplace($_[0],$GakuUra::doc_root);
		my $h = $GakuUra::data_dir.'/home/html/';
		$u=$GakuUra::u_root.'?Page='.(rreplace(rreplace(lreplace($_[0],$h),'.html'),'.md')=~s/\//::/ogr) if (str_starts_with $_[0],$h);
	}
	$u;
}
sub choose_group{join'',map{'<option>'.$_.'</option>'}grep{to_int($_)==0&&'0'ne$_}@{$_[0]};}
sub upload{
	my ($fk,$to,$user_data) = @_;
	my ($t,$n,$e);
	if (ref $fk eq 'ARRAY'){
		($t,$n,$e) = @$fk;
	} else {
		$t = $fk->{'tmp_name'};
		$n = $fk->{'name'};
		$e = $fk->{'error'};
	}
	if ($t && to_int($e)==0 && -f$t && not_empty($n) && GakuUraUser::permitted($to,$user_data,1,0)){
		make_path(dirname($to)) unless -e dirname($to);
		move_uploaded_file($t,$to);
		my $l = get($to, 1);
		if ($l && index($l,'#!/')==0){
			chmod(0745,$to);
		} else {
			chmod(0644,$to);
		}
	}
}
sub get_msg{
	my ($file,$csrf_token,$uid) = @_;
	my $r = '';
	return $r unless -f$file;
	foreach my $row(get_rows($file, 1)){
		my @d = split("\t", $row);
		next if(@d<3);
		my $from = get($GakuUraUser::user_list_file, $d[1]+1);
		my $nm = 'Unknown';
		if ($from){
			$nm = {GakuUraUser::user_data_convert(split("\t",$from))}->{'name'};
		}
		$r .= '<dl><dt><a href="?'.$nm.'">'.$nm.'</a> <span class="date">';
		$r .= date('Y/m/d H:i',$d[2]).'('.WEEK_LIST->{'ja'}->[date('w',$d[2])].'曜日';
		if (date('d',$d[2]) == date('d')){
			$r .= ', 今日';
		} elsif (date('m',$d[2]) == date('m')){
			$r .= ', 今月';
		} elsif (date('Y',$d[2]) == date('Y')){
			$r .= ', 今年';
		}
		$r .= ')</span>';
		if ($uid==undef || $uid==to_int($d[1])){
			my $eid = rreplace(basename($file),'.tsv').'-'.$d[0];
			$r .= '<form method="POST" class="edit" id="edit_'.$eid.'">';
			my %f = ('csrf_token',$csrf_token,'submit','edit','area',$eid);
			while (my ($k,$v) = each(%f)){
				$r .= '<input type="hidden" name="'.$k.'" value="'.$v.'">';
			}
			$r .= '<button type="submit">🗑Delete</button></form>';
		}
		$r .= '</dt><dd>'.$d[3].'</dd></dl>';
	}
	$r;
}
sub set_otp{
	my $f = one_time_pass(12, 24);
	my $o = one_time_pass(10, 12);
	$_SESSION{$GakuUraUser::SKEY_MAIL} = $f;
	file_put_contents($GakuUraUser::mail_dir.'/'.$f, $_[0]."\t".$o, LOCK_EX);
	GakuUra::html_mail($_[0], '認証コードのお知らせ', '<p>認証コード(OTP): '.$o.'</p><p>このメールに心当たりが無い場合はメッセージを無視してください。</p>');
}
sub main{
	GakuUra::GakuUra($_[0]);
	return 0 if EXITED;
	my $from = $_[1]//'home';
	GakuUraUser::GakuUraUser();
	return 0 if EXITED;
	my @api_args = ();
	my $submit = $_POST{'submit'}//$_POST{'submit_type'}//'';
	my $csrf_token = $_POST{'csrf_token'}//'';
	my $is_async = exists($_GET{'async'})||exists($_POST{'async'});
	my %l = GakuUraUser::login_check();
	my $is_login = $l{'result'};
	my $user_data = $l{'user_data'}//{};
	my %replace = ('GAKU_URA_VERSION',GAKU_URA_VERSION,'CONFIG','','WARNING','','FOR_ADMIN','','API_ARGS','','WEB_OPEN','');
	if ($from eq 'home'){
		#ユーザーホーム
		return exit_mv('./login/') if !$is_login;
		if ($submit && GakuUra::check_csrf_token('user_home', $csrf_token, 1)){
			if ($submit eq 'logout'){
				delete $_SESSION{$GakuUraUser::SKEY_ID};
				delete $_SESSION{$GakuUraUser::SKEY_NAME};
				delete $_SESSION{$GakuUraUser::SKEY_PASSWD};
				return exit_mv('./');
			} elsif ($submit eq 'user_info' && list_isset(\%_POST,'user_name','mail','new_passwd','profile')){
				$user_data->{'name'}=$_POST{'user_name'} if(!GakuUraUser::user_exists($_POST{'user_name'}));
				$user_data->{'mail'}=$_POST{'mail'} if(!$GakuUraUser::is_auth_mail&&!GakuUraUser::user_exists('',$_POST{'mail'}));
				$user_data->{'passwd'}=password_hash($_POST{'new_passwd'},PASSWORD_DEFAULT) if(not_empty($_POST{'new_passwd'}));
				$user_data->{'profile'} = $_POST{'profile'}=~s/\n/&#10;/ogr;
				my $a = $_POST{'group'}//'';
				my @g = @{$user_data->{'group'}};
				$user_data->{'group'}=[$user_data->{'admin'},$a,@g] if grep{$_ eq $a}@g;
				if (GakuUraUser::change_user_data($user_data) == 0){
					$_SESSION{$GakuUraUser::SKEY_NAME} = $user_data->{'name'};
					$_SESSION{$GakuUraUser::SKEY_PASSWD} = $user_data->{'passwd'};
					my $f = filter_mail($_POST{'mail'});
					if ($f&&!GakuUraUser::user_exists('',$f)&&$user_data->{'mail'}ne$f&&$GakuUraUser::is_auth_mail){
						return exit_mv('./mail/') if set_otp($f);
					}
				}
				return exit_mv('./');
			} elsif (str_ends_with($submit,'_message') && exists $_POST{'message'}){
				my $stype = rreplace($submit, '_message');
				my $msg = to_html(h($_POST{'message'}));
				if (not_empty($_POST{'message'}) && ($stype ne 'session'||not_empty($_POST{'to'}//''))){
					my $to = ($stype eq 'session')?h($_POST{'to'}):undef;
					my $r = GakuUraUser::send_message($to, $msg, $user_data->{'id'});
					if ($r == -1){
						$replace{'WARNING'} = 'そのようなユーザーは存在しません。';
					} elsif ($r == 1){
						$replace{'WARNING'} = '送信失敗';
					}
				} else {
					$replace{'WARNING'} = 'メッセージまたは宛先が空です。';
				}
			} elsif ($submit eq 'edit' && index($_POST{'area'}//'','-')>-1){
				my $r = GakuUraUser::delete_message(split('-',$_POST{'area'},2), $user_data->{'id'});
				if ($r){
					if ($r == -1){
						$replace{'WARNING'} = 'このメッセージは存在しません。';
					} elsif ($r == 1){
						$replace{'WARNING'} = '許可が無いなどの理由で失敗しました。';
					}
				}
			}
		}
		if ($GakuUra::url_param eq ''){
			$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('user_home');
			$replace{uc$_}=$user_data->{$_} foreach('name','mail','profile','admin');
			$replace{'GROUP0'} = $user_data->{'group'}->[1]//'';
			$replace{'GROUP'} = choose_group($user_data->{'group'});
			$replace{'EDIT_CUSTOM_MSG'} = '';
			my $cf = realpath($GakuUraUser::user_dir.'/html/custom');
			if (GakuUraUser::permitted($cf.'/custom.html',$user_data,1)){
				$replace{'EDIT_CUSTOM_MSG'} = '<a href="admin/?Dir='.lreplace(lreplace($cf,$user_data->{'own_path'}),'/').'&File=custom.html">編集する</a>';
			}
			my $a = $GakuUraUser::user_dir.'/html/home_admin.html';
			$replace{'PERMIT'} = 'guest user';
			if ($user_data->{'admin'}>=$GakuUraUser::admin_revel && -f $a){
				my $rp = $replace{'NAME'};
				$replace{'FOR_ADMIN'} = ((-f$a)?file_get_contents($a):'')=~s/\Q{NAME}\E/$rp/r;
				$replace{'PERMIT'} = 'ファイル管理機能が利用可能(以下のディレクトリがアクセス可能:'.$user_data->{'own_dir'}.')<br>';
				if (($GakuUra::config{'login.admin_block'}// 0)>=$user_data->{'admin'}){
					$replace{'PERMIT'} .= 'アクセス制限されています。<br>';
					foreach my $t('block_readonly','block_dir_download','deny_ftype','allow_ftype'){
						$replace{'PERMIT'} .= $t.'='.($GakuUra::config{'login.'.$t}//'empty').'<br>';
					}
				}
				$replace{'PERMIT'} .= '*別のグループを有効化することで、権限が変わる場合があります。';
			}
			$replace{'SESSION_MSG'} = get_msg($GakuUraUser::message_dir.'/to_'.$user_data->{'id'}.'.tsv', $replace{'CSRF_TOKEN'});
			$replace{'THREAD_MSG'} = get_msg($GakuUraUser::message_dir.'/1.tsv', $replace{'CSRF_TOKEN'}, $user_data->{'id'});
		} else {
			$from = 'user_page';
			my $i = GakuUraUser::user_exists(h(GakuUraUserH($GakuUra::url_param)));
			return GakuUra::not_found() if $i==0;
			my %u = GakuUraUser::user_data_convert(split("\t", get($GakuUraUser::user_list_file, $i+1)));
			$replace{'NAME'} = $u{'name'};
			$replace{'ADMIN'} = $u{'admin'};
			$replace{'PROFILE'} = to_html(($u{'profile'}//'')=~s/\Q&#10;\E/\n/ogr);
		}
		if ($is_async){
			GakuUra::content_type('application/json;charset=UTF-8');
			echo json_encode(\%replace, JSON_UNESCAPED_UNICODE);
			return 0;
		}
	} elsif ($from eq 'admin'){
		#管理機能
		if (!$is_login){
			http_response_code(302);
			if ($is_async){
				$_SESSION{$GakuUraUser::SKEY_FROM}=($_SERVER['REQUEST_URI']//'')=~s/(\Q&download\E|\Q&async\E)//ogr;
				return -1;
			}
			return exit_mv('../login/');
		}
		return GakuUra::not_found() if $user_data->{'admin'}<$GakuUraUser::admin_revel;
		my $is_edit_mode = 0;
		my $menu = $_GET{'Menu'}//'';
		my $c_root = $user_data->{'own_path'};
		my $current_dir = $c_root;
		my $uri_dir = h(($_GET{'Dir'}//'')=~s/\.\.//ogr);
		my %perm_list = ('no',0,'DIR',0755,'CGI',0745,'CGI2',0755,'STATIC',0644,'STATIC2',0666,'MPRIVATE',0604,'PRIVATE',0600);
		$replace{'TITLE'} = '管理機能';
		$api_args{'max_file_uploads'} = MAX_FILE_UPLOADS;
		#要点ファイルショートカット
		my @scut = ();
		$api_args{'u_root'} = $GakuUra::u_root;
		if (GakuUraUser::permitted($GakuUra::d_root,$user_data)){
			$api_args{'d_root'} = lreplace(lreplace($GakuUra::d_root,$c_root), '/');
			push(@scut,'<a href="?Dir='.$api_args{'d_root'}.'">TOP</a>');
		}
		#shortcut dir
		my @sd = ($GakuUra::data_dir,'data dir',$GakuUra::system_dir.'/main','main files',$GakuUra::data_dir.'/default','templates',$GakuUra::data_dir.'/home','homeages',$GakuUraUser::user_dir.'/html/custom','custom');
		for (my $i = 0;$i < @sd;$i+=2){
			push(@scut,'<a href="?Dir='.lreplace($c_root eq $sd[$i]?'':lreplace($sd[$i],$c_root),'/').'">'.$sd[$i+1].'</a>') if(GakuUraUser::permitted(realpath($sd[$i]),$user_data));
		}
		#shortcut file admin
		if ($user_data->{'admin'} >= 4){
			my @sf = ($GakuUra::config_file,'config',$GakuUraUser::user_list_file,'users');
			for (my $i = 0;$i < @sf;$i+=2){
				my $b = basename($sf[$i]);
				if (GakuUraUser::permitted($sf[$i],$user_data)){
					my $j = '<a href="?Dir='.lreplace(lreplace(rreplace($sf[$i],'/'.$b),$c_root),'/').'&File='.$b.'">'.$sf[$i+1].'</a>';
					push(@scut, $j);
					$replace{uc($sf[$i+1])} = $j;
				}
			}
		}
		$replace{'SHORTCUT'} = join('|', @scut);
		#現在位置を特定
		my $d = realpath($c_root.'/'.$uri_dir);
		if (-d $d){
			$current_dir = $d;
		} elsif ($is_async){
			http_response_code(404);
			return 1;
		} else {
			$uri_dir = '';
		}
		#投稿
		if ($submit && GakuUra::check_csrf_token('admin__'.$submit,$csrf_token,1)){
			if ($user_data->{'admin'}<($GakuUra::config{'login.admin_block'}// 0)){
				GakuUraUser::log_report('fm_post',$user_data);
				return GakuUra::not_found(0,'権限がありません。');
			}
			if ($submit eq 'edit_file' && list_isset(\%_POST,'name','new_name','new_path','perm') && index($_POST{'name'},'..')==-1 && index($_POST{'name'}, '/')==-1 && -f($current_dir.'/'.h($_POST{'name'})) && exists($perm_list{$_POST{'perm'}})){
				my $path = $current_dir.'/'.h($_POST{'name'});
				if (!GakuUraUser::permitted($path,$user_data,1)){
					if ($is_async){
						http_response_code(403);
						return 4;
					}
					return GakuUra::not_found(0,'権限がありません。');
				}
				if (($_POST{'extract'}//'')eq'yes'){
					file_extract($path, $current_dir);
				}
				if (($_POST{'remove'}//'')eq'yes'){
					unlink($path);
					return exit_mv('./?Dir='.$uri_dir);
				} else {
					chmod($perm_list{$_POST{'perm'}},$path) if$_POST{'perm'}ne'no';
					if (not_empty($_POST{'new_name'})){
						my $n = h($_POST{'new_name'});
						my $p = $current_dir.'/'.$n;
						my $d = h($_POST{'new_path'});
						if (not_empty($d)){
							$d='/'.$d if !str_starts_with($d,'/');
							$d.='/' if !str_ends_with($d,'/');
							make_path($c_root.$d) unless -e($c_root.$d);
							$p = $c_root.$d.$n;
						}
						if (!(-e$p) && GakuUraUser::permitted($p,$user_data,1) && rename($path,$p)){
							$path = $p;
							$uri_dir = lreplace(lreplace(rreplace($path,$n),$c_root),'/');
							$_GET{'File'} = $n;
						}
					}
					file_put_contents($path,$_POST{'content'},LOCK_EX) if exists $_POST{'content'};
				}
				return exit_mv('?Dir='.$uri_dir.'&File='.$_GET{'File'}.'&Menu=edit');
			} elsif ($submit eq 'edit_dir' && list_isset(\%_POST,'new_name','new_path','perm') && exists($perm_list{$_POST{'perm'}})){
				return GakuUra::not_found(0,'権限がありません。') if !GakuUraUser::permitted($current_dir,$user_data,1);
				if (($_POST{'remove'}//'')eq'yes'){
					rmdir_all($current_dir);
				} else {
					chmod($perm_list{$_POST{'perm'}},$current_dir) if$_POST{'perm'}ne'no';
					my $n = h($_POST{'new_name'});
					my $d = h($_POST{'new_path'});
					my $p = up_to($current_dir).'/'.$n;
					if (not_empty($d)){
						$d='/'.$d if !str_starts_with($d,'/');
						$d.='/' if !str_ends_with($d,'/');
						make_path($c_root.$d) unless -e($c_root.$d);
						$p = $c_root.$d.$n;
					}
					if (not_empty($n) && !(-e$p) && GakuUraUser::permitted($p,$user_data,1) && rename($current_dir,$p)){
						$uri_dir = lreplace(lreplace($p,$c_root),'/');
					}
				}
				return exit_mv('?Dir='.up_to($uri_dir));
			} elsif ($submit eq 'new' && list_isset(\%_POST,'new','name')){
				my $a = $_POST{'group'}//'';
				if (($user_data->{'group'}->[1]//'') ne $a){
					my @g = @{$user_data->{'group'}};
					$user_data->{'group'}=[$user_data->{'admin'},$a,@g] if grep{$_ eq $a}@g;
					GakuUraUser::change_user_data($user_data);
					return exit_mv('./?Dir='.$uri_dir);
				}
				my $template_dir = $GakuUra::data_dir.'/default/file';
				my $name = h($_POST{'name'}=~s/(\/|\.\.|\\)//ogr);
				my $nw = $_POST{'new'};
				if (str_starts_with($nw,'/')){
					return GakuUra::not_found(0,'権限がありません。') if !GakuUraUser::permitted($GakuUra::d_root.$nw,$user_data,1,0);
					file_put_contents($template_dir.$nw,'',LOCK_EX) if !(-e $template_dir.$nw);
				}
				if ($nw eq '.htaccess'){
					file_put_contents($current_dir.$nw, '', LOCK_EX);
				} elsif ($nw eq '/sitemap.xml'){
					my $f = $template_dir.$nw;
					my @url_list = ('');
					foreach my $i(path_list($GakuUra::data_dir.'/home/html')){
						push(@url_list,mkurl($i)) if -f$i&&to_int(basename($i))==0 && !str_starts_with(basename($i),'index.');
					}
					push(@url_list,$GakuUra::u_root.'users/') if to_int($GakuUra::config{'login.enable'}//0)==1;
					my $t = join('', map{'<url><loc>'.rreplace($GakuUra::domain,'/').$_.'</loc></url>'."\n"}array_unique(@url_list));
					my $s = file_get_contents($f)=~s/\Q{URL_LIST}\E/$t/r;
					file_put_contents($GakuUra::d_root.$nw, $s, LOCK_EX);
					return exit_mv('?Dir='.lreplace(lreplace($GakuUra::d_root,$c_root),'/').'&File='.basename($f).'&Menu=edit');
				} elsif ($nw eq '/robots.txt'){
					my $s = file_get_contents($template_dir.$nw);
					my $d = $GakuUra::domain;
					$s =~ s/\Q{DOMAIN}\E/$d/;
					file_put_contents($GakuUra::d_root.$nw, $s, LOCK_EX);
					return exit_mv('?Dir='.lreplace(lreplace($GakuUra::d_root,$c_root),'/').'&File=robots.txt&Menu=edit');
				} elsif (not_empty($name) && !(-e $current_dir.'/'.$name)){
					my $new_path = $current_dir.'/'.$name;
					return GakuUra::not_found(0,'このファイルの作成権限はありません。') if !GakuUraUser::permitted($new_path,$user_data,1);
					if ($nw eq 'folder'){
						eval{make_path($new_path)};
					} elsif ($nw eq 'file'){
						file_put_contents($new_path,'',LOCK_EX);
					} else {
						my %r = ('DIRNAME','','GKR_DIR','','DOMAIN',$GakuUra::domain,'GAKU_URA_VERSION',GAKU_URA_VERSION,'SITE_TITLE',$GakuUra::config{'title'}//'?');
						if (!str_ends_with($new_path,'.'.$nw) && grep{$_ eq $nw}('php','html','css','js','pl','py','db')){
							$new_path .= '.'.$nw;
						}
						my $t = $template_dir.'/index.'.$nw;
						if ($current_dir eq $GakuUra::system_dir.'/main'){
							$t=$template_dir.'/main.php' if $nw eq 'php';
							if ($nw eq 'pl'){
								$t = $template_dir.'/main.pm';
								$nw = 'pm';
								$new_path = rreplace($new_path,'pl',$nw);
							}
						} elsif (str_starts_with($current_dir,$GakuUra::d_root)){
							$r{'DIRNAME'} = basename($current_dir);
							$r{'GKR_DIR'} = '../'x substr_count(lreplace($current_dir,$GakuUra::d_root),'/');
							$r{'GKR_DIR'}='./'.$r{'GKR_DIR'} if $nw eq 'pl' && $r{'GKR_DIR'}eq'';
						}
						my $s = "\n";
						$s=file_get_contents($t) if -f $t;
						while (my($k,$v) = each(%r)){
							$s =~ s/\Q{$k}\E/$v/g;
						}
						file_put_contents($new_path, $s, LOCK_EX);
						chmod(0745,$new_path) if grep{$_ eq $nw}('py','pl');
						if ($nw eq 'db'){
							return exit_mv('./?Dir='.$uri_dir.'&File='.$name.'&Menu=edit_db');
						}
					}
				}
				#アップロード
				while (my($k,$v) = each(%_FILES)){
					my $t = $_FILES{$k}->{'tmp_name'}//'';
					my $n = $_FILES{$k}->{'name'}//'';
					if (ref $t eq 'ARRAY'){
						my $c = @$t;
						for (my $i = 0;$i < $c;++$i){
							my $t = $_FILES{$k}->{'tmp_name'}->[$i];
							my $n = $_FILES{$k}->{'name'}->[$i]//'';
							my $f = $current_dir.'/'.($_FILES{$k}->{'full_path'}->[$i]//$n);
							upload([$t,$n,$_FILES{$k}->{'error'}->[$i]], $f, $user_data);
						}
					} else {
						upload($_FILES{$k}, $current_dir.'/'.$n, $user_data);
					}
				}
				return exit_mv('./?Dir='.$uri_dir);
			} elsif ($submit eq 'edit_db'&&list_isset(\%_POST,'dbtype','dbname','query','table','import_name')){
				#SQLite
				my $current_table = h($_POST{'table'}//'');
				my $change_table = h($_POST{'table_name'}//'');
				my $dbname = h($_POST{'dbname'}=~s/(\.\.|\/)//ogr);
				my $table = h($_POST{'ctable'});
				if ($_POST{'dbtype'}eq'sqlite' && -f $current_dir.'/'.$dbname && GakuUraUser::permitted($current_dir.'/'.$dbname,$user_data,1)){
					my $g = GakuUraSQL->new($_POST{'dbtype'}, $current_dir.'/'.$dbname);
					#インポート
					my $tn = $_FILES{'file'}->{'tmp_name'};
					if ($tn && -f $tn){
						open(my $fp, '<:raw', $tn);
						my $n = h($_FILES{'file'}->{'name'});
						if (my $p=index($n,'.')){
							$n = substr($n,0,$p);
						}
						$n =~ s/[\.-]//og;
						my @a = ();
						my $sep = str_ends_with($n,'.tsv')?"\t":',';
						while (my $l = <$fp>){
							my @r = ();
							foreach my $i(split_p($sep,$l)){
								push(@r, $i=~s/^["']|["']$//ogr);
							}
							push(@a, \@r);
						}
						$n=$_POST{'import_name'} if not_empty($_POST{'import_name'});
						$g->import($n, \@a, ($_POST{'first_is_col'}//'')eq'true', 1);
						close($fp);
					}
					#削除とtable切替を同時に行うと切替の優先で意図しない削除を防止
					if ($g->table_exists($table)){
						$g->finish();
						return exit_mv('./?Dir='.$uri_dir.'&File='.$dbname.'&Menu='.$submit.'&table='.$table);
					}
					if ($current_table eq ''){
						my @tl = $g->get_tables();
						$current_table = $tl[0]//'';
					}
					#table削除
					if (($_POST{'remove_table'}//'')eq'true' && not_empty($current_table)){
						$g->remove_table($current_table);
						$g->finish();
						return exit_mv('./?Dir='.$uri_dir.'&File='.$dbname.'&Menu='.$menu);
					}
					#SQL文実行
					my $sql = $_POST{'query'};
					if (!not_empty($sql) && ($_POST{'export'}//'')eq'true'){
						GakuUra::content_type('text/plain');
						header('Content-Description:File Transfer');
						header('Content-Disposition:attachment;filename="'.$current_table.'.csv"');
						echo $g->export($current_table);
						$g->finish();
						return 0;
					}
					if (not_empty($sql)){
						GakuUra::content_type('text/plain');
						my @r = $g->exec($sql);
						if (@r && (index(uc($sql),'SELECT ')==0||index(uc($sql),'SHOW ')==0)){
							foreach my $l(@r){
								while (my ($k,$v) = each(%$l)){
									echo "$k:$v\n";
								}
								echo "\n";
							}
							$g->finish();
							return 0;
						}
						if ($g->error_msg){
							echo $g->error_msg;
							$g->finish();
							return 0;
						}
					}
					#table名変更
					if ($change_table && $change_table!=$current_table){
						$current_table=$change_table if $g->change_table($current_table,$change_table);
					}
					#列変更
					my @c = $g->get_cols($current_table);
					my $i = 0;
					foreach my $j(@c){
						if ($j ne $g->id_col && ($_POST{'col,'.$j}//'')ne'' && $_POST{'col,'.$j}ne$j){
							$c[$i]=$_POST{'col,'.$j} if $g->change_col($current_table,$j,$_POST{'col,'.$j});
						}
						++$i;
					}
					#id列が無いデータベースは未対応
					if (grep{$_ eq $g->id_col}@c){
						foreach my $r($g->get_rows($current_table)){
							if (exists($r->{$g->id_col}) && ($_POST{'remove_row,'.$r->{$g->id_col}}//'') eq 'true'){
								#行削除
								$g->remove_row($current_table, $g->id_col.'=?', [$r->{$g->id_col}]);
							} else {
								#行編集
								my $is_change = 0;
								my %change_row = ();
								foreach my $k(@c){
									if (exists($_POST{$r->{$g->id_col}.','.$k}) && $_POST{$r->{$g->id_col}.','.$k}ne$r->{$k}//''){
										$change_row{$k} = $_POST{$r->{$g->id_col}.','.$k};
										$is_change = 1;
									}
								}
								$g->change_row($current_table,\%change_row,$g->id_col.'=?',[$r->{$g->id_col}]) if $is_change;
							}
						}
					}
					#行追加
					my $is_add = 0;
					my %add = ();
					my $nl = 'new,';
					foreach my $i(@c){
						if ($i ne $g->id_col && not_empty($_POST{$nl.$i}//'')){
							$is_add = 1;
							$add{$i} = $_POST{$nl.$i};
						}
					}
					$g->append_row($current_table,\%add) if $is_add;
					$g->finish();
					return exit_mv('./?Dir='.$uri_dir.'&File='.basename($dbname).'&Menu='.$submit.'&table='.$current_table);
				}
			} elsif ($submit eq 'upgrade' && $user_data->{'admin'}>=4 && index($GakuUra::d_root,$c_root)==0 && exists($_POST{'reupgrade'})){
				#upgrade
				$replace{'FORM'} = '<a href="../">戻る</a>';
				$replace{'GAKU_URA_FILES'} = join('&#10;', GakuUra::GAKU_URA_FILES);
				$replace{'UPGRADE_IGNORE'} = join('&#10;',GakuUra::UPGRADE_IGNORE).'&#10;'.($GakuUra::config{'upgrade.ignore'}//'');
				if (exists($_POST{'file'}) && $_POST{'reupgrade'}eq'true' && -f($GakuUra::data_dir.'/'.$_POST{'file'})){
					my $r = GakuUra::upgrade($GakuUra::data_dir.'/'.$_POST{'file'});
					unlink($GakuUra::data_dir.'/'.$_POST{'file'});
					my $m = '完了(success)';
					$m='失敗(failed)' if $r!=0;
					$m .= ' status:'.$r;
					$replace{'ERROR_MSG'} = $m;
				} else {
					my @d;
					my $f = $_FILES{'file'}->{'tmp_name'}//'';
					my $a = $GakuUra::data_dir.'/'.($_FILES{'file'}->{'name'}//'');
					my $r = GakuUra::upgrade($f,\@d);
					move_uploaded_file($f, $a);
					my $m = '成功(success)';
					if ($r == 1){
						$m = '失敗(invalid file)';
					} elsif ($r == 2){
						$m = '失敗(cannot extract)';
					} elsif ($r == 3){
						$m = '警告(ファイル:'.join(',',@d).' は廃止されました)';
					} elsif ($r == 4){
						$m = '失敗(permission denied)';
					}
					$m .= ' status:'.$r;
					if ($r==0 || $r==3){
						$m .= '<b>操作はまだ完了していません。</b>アップグレード対象のファイル一覧が更新されたので、以下のボタンを押して完了してください。';
						$m.=join(',',@d).' は廃止されました。' if $m==3;
						$m .= '<form method="POST"><label><button type="submit" name="submit" value="'.$submit.'">完了</button></label><input type="hidden" name="csrf_token" value="'.GakuUra::set_csrf_token('admin__upgrade').'"><input type="hidden" name="file" value="'.basename($a).'"><input type="hidden" name="reupgrade" value="true"></form>';
					} else {
						$m .= '失敗しました。';
					}
					$replace{'ERROR_MSG'} = $m;
				}
				return GakuUra::htmlf('users', 'upgrade', \%replace);
			} else {
				return form_die();
			}
			return exit_mv($GakuUra::here);
		}
		#upgrade menu
		if ($menu eq 'upgrade'){
			$from = 'upgrade';
			$replace{'ERROR_MSG'} = $user_data->{'admin'}>=4?'<a href="../#reginfo">グループを変更してください</a>':'権限がありません';
			$replace{'FORM'} = '';
			$replace{'GAKU_URA_FILES'} = join('&#10;', GakuUra::GAKU_URA_FILES);
			$replace{'UPGRADE_IGNORE'} = join('&#10;',GakuUra::UPGRADE_IGNORE).'&#10;'.($GakuUra::config{'upgrade.ignore'}//'');
			if ($user_data->{'admin'}>=4 && str_starts_with($GakuUra::d_root,$c_root)){
				$replace{'ERROR_MSG'} = '';
				my $f = $GakuUraUser::user_dir.'/html/upgrade_form.html';
				$replace{'FORM'} = (-f$f)?file_get_contents($f):'';
				remove_comment_rows($replace{'FORM'}, '<!--','-->');
				my $c = GakuUra::set_csrf_token('admin__upgrade');
				$replace{'FORM'} =~ s/\Q{CSRF_TOKEN}\E/$c/;
			}
		} elsif (($_GET{'File'}//'')ne'' && index($_GET{'File'},'..')==-1 && index($_GET{'File'}, '/')==-1){
			#ファイルがある
			my $bname = h($_GET{'File'});
			my $current_file = $current_dir.'/'.$bname;
			if (!(-f $current_file)){
				if ($is_async){
					http_response_code(404);
					return 2;
				}
				return exit_mv('?Dir='.$uri_dir);
			}
			return GakuUra::not_found(0,'権限がありません。') if !GakuUraUser::permitted($current_file,$user_data);
			my $editable = not -B $current_file;
			if (exists $_GET{'download'} || (!$editable&&index($menu,'edit')!=0)){
				if (!GakuUraUser::permitted($current_file,$user_data,0,1)){
					GakuUraUser::log_report('fm_get',$user_data);
					return GakuUra::not_found(0,'権限がありません。');
				}
				header('Content-Description:File Transfer');
				GakuUra::content_type(mime_content_type($current_file));
				header('Content-Disposition:inline;filename="'.$bname.'"');
				header('Expires:0');
				header('Cache-Control:must-revalidate');
				header('Pragma:public');
				header('Content-Length:'.(-s $current_file));
				readfile($current_file);
				return 0;
			}
			$replace{'TITLE'} = lreplace($current_file, $c_root);
			$replace{'EXIT'} = '?Dir='.$uri_dir;
			if ($menu eq 'edit_db'){
				#データベース編集
				$from = 'admin_edit_table';
				$replace{'SUBMIT_TYPE'} = 'edit_db';
				$replace{'DBTYPE'} = 'sqlite';
				$replace{'DBNAME'} = $bname;
				$replace{'COLS'} = '';
				$replace{'ROWS'} = '';
				$replace{'TABLE_LIST'} = '';
				my $g = GakuUraSQL->new('sqlite', $current_file);
				my @tl = $g->get_tables();
				my $t = $_GET{'table'}//'';
				$t=$tl[0]//'' if $t eq '';
				if (@tl>0 && $g->table_exists($t)){
					my @c = $g->get_cols($t);
					my %ci = $g->get_cols_type($t);
					$replace{'COLS'} = '<th style="width:3em;"></th>';
					foreach my $i(@c){
						if ($i eq $g->id_col){
							$replace{'COLS'} .= '<th style="width:3em;">'.h($i).'</th>';
						} else {
							$replace{'COLS'} .= '<th><input type="text" name="col,'.h($i).'" value="'.h($i).'" style="width:100%;border:0;outline:0;"><i style="font:.8em/1 sans-serif;display:block;text-align:left;">'.$ci{$i}.'</i></th>';
						}
					}
					foreach my $r($g->get_rows($t)){
						my $i = $r->{$c[0]};
						$replace{'ROWS'} .= '<tr><td><label><input type="checkbox" name="remove_row,'.h($i).'" value="true">削除</label></td>';
						foreach my $j(@c){
							my ($k,$v) = ($j,$r->{$j}//'');
							if ($k eq $g->id_col){
								$replace{'ROWS'} .= '<td>'.h($v).'</td>';
							} elsif (grep{$_ eq $k}@c){
								$replace{'ROWS'} .= '<td><input type="text" name="'.h($i).','.h($k).'" value="'.h($v//'').'"></td>';
							}
						}
						$replace{'ROWS'} .= '</tr>';
						++$i;
					}
					$replace{'ROWS'} .= '<tr><td>追加</td>';
					foreach my $r(@c){
						if ($r eq $g->id_col){
							$replace{'ROWS'} .= '<td></td>';
						} else {
							$replace{'ROWS'} .= '<td><input type="text" name="new,'.h($r).'"></td>';
						}
					}
					$replace{'ROWS'} .= '</tr>';
				} else {
					$t = '';
				}
				$replace{'TABLE'} = h($t);
				foreach my $i(@tl){
					$replace{'TABLE_LIST'}.='<option>'.h($i).'</option>' if $i ne $t;
				}
				$g->finish();
			} else {
				#編集
				$is_edit_mode = 1;
				my $d = '?Dir='.$uri_dir.'&File='.$bname.'&download';
				$replace{'PATH'} = lreplace($current_dir, $c_root);
				$replace{'NAME'} = $bname;
				$replace{'PERM'} = file_perm($current_file);
				$replace{'SUBMIT_TYPE'} = 'edit_file';
				my $et = EXTRACT_TYPE=~s/^\/|(\/i*)$//ogr;
				my $m = mime_content_type($current_file);
				my $f = '';
				my $cfl = lc($current_file);
				if (str_ends_with($cfl,'.db')){
					$f = '<p><a href="?Dir='.$uri_dir.'&File='.$bname.'&Menu=edit_db">tableを編集</a></p>';
				} elsif ($cfl=~m/$et/o){
					$f = '<p><label><input type="checkbox" name="extract" value="yes">展開する</label></p>';
				}
				if ($editable){
					my $c = lf(h(file_get_contents($current_file)))=~s/\t/&#9;/ogr=~s/\n/&#10;/ogr;
					$f .= '<p><label><textarea rows="25" name="content" id="text">'.$c.'</textarea></label></p>';
				} elsif (str_starts_with($m,'image/')){
					$f .= '<p><img style="max-width:100%;height:auto;" src="'.$d.'"></p>';
				} elsif (str_starts_with($m,'audio/')){
					$f .= '<p><audio controls src="'.$d.'"></audio></p>';
				} elsif (str_starts_with($m,'video/')){
					$f .= '<p><video controls src="'.$d.'"></video></p>';
				}
				$replace{'FORM_AFTER'} = $is_async?'':$f;
				$replace{'DOWNLOAD'} = $d;
				my $u = mkurl($current_file);
				$replace{'WEB_OPEN'}='<a href="'.$u.'" target="_blank">WEBで開く</a>' if $u ne '';
			}
			$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('admin__'.$replace{'SUBMIT_TYPE'});
		} elsif (not_empty($uri_dir) && $menu eq 'edit'){
			#ディレクトリの編集
			return GakuUra::not_found(0,'権限がありません。') if !GakuUraUser::permitted($current_dir,$user_data,1,0);
			$replace{'FORM_AFTER'} = '';
			$is_edit_mode = 1;
			my $bname = basename($current_dir);
			$replace{'TITLE'} = lreplace($current_dir, $c_root);
			$replace{'EXIT'} = '?Dir='.up_to($uri_dir);
			$replace{'PATH'} = lreplace(up_to($current_dir), $c_root);
			$replace{'NAME'} = $bname;
			$replace{'PERM'} = file_perm($current_dir);
			$replace{'SUBMIT_TYPE'} = 'edit_dir';
			$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('admin__edit_dir');
			$replace{'WEB_OPEN'}='<a href="'.lreplace($current_dir,$GakuUra::doc_root).'" target="_blank">WEBで開く</a>' if index($current_dir,$GakuUra::doc_root)==0;
			$replace{'DOWNLOAD'} = '?Dir='.$uri_dir.'&download';
		} elsif (exists $_GET{'download'}){
			return GakuUra::not_found(0,'権限がありません。') if !GakuUraUser::permitted($current_dir,$user_data,0,1);
			if (!file_compress($current_dir, $_GET{'type'}//'tar.gz', undef)){
				return GakuUra::not_found(0,'圧縮失敗');
			}
			return 0;
		} else {
			return GakuUra::not_found(0,'権限がありません。') if !GakuUraUser::permitted($current_dir,$user_data);
			$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('admin__new');
			my $l = '';
			for (my $i=dirname($uri_dir);$i ne (my $j=dirname($i));$i=$j){
				$l = '/<a href="?Dir='.$i.'">'.basename($i).'</a>'.$l
			}
			$replace{'PATH'} = '<a href="./">[root]</a>'.$l.'/'.basename($uri_dir);
			my $p = '';
			#先頭の/禁止
			my $u = $uri_dir;
			$u.='/' if $u ne '';
			my @files = scandir($current_dir, SCANDIR_SORT_DESCENDING);
			foreach my $f(@files){
				next if $f eq '.'||$f eq '..';
				my $file = $current_dir.'/'.$f;
				my $fmt = '<tr><td><a href="?Dir=%s"%s url="'.mkurl($file).'">'.$f.'</a></td><td><a href="?Dir=%s&Menu=edit">編集</a></td><td>%s '.file_perm($file).'</td><td>'.date('Y-m/d H:i',(lstat($file))[9]).'</td></tr>';
				if (-d $file){
					$p .= sprintf($fmt, $u.$f,' class="dir"',$u.$f,scandir($file)-2 .'item');
				} else {
					my $e = str_ends_with($f,'.db')?'&Menu=edit_db':'';
					$p .= sprintf($fmt, $uri_dir.'&File='.$f.$e,'',$uri_dir.'&File='.$f,mime_content_type($file).' '.fsz($file));
				}
			}
			$replace{'FILE_LIST'} = $p;
			$replace{'GROUP'} = choose_group($user_data->{'group'});
		}
		if ($is_edit_mode){
			if ($is_async){
				GakuUra::content_type('application/json;charset=UTF-8');
				echo json_encode(\%replace, JSON_UNESCAPED_UNICODE);
				return 0;
			}
			$from = 'admin_edit';
		}
	} elsif ($from eq 'login'){
		#ログイン
		return exit_mv('../') if($is_login);
		if (list_isset(\%_POST,'user_name','passwd') && GakuUra::check_csrf_token('login',$csrf_token,1)){
			my $name = h($_POST{'user_name'});
			my $passwd = $_POST{'passwd'};
			my $m = ($_POST{'mail'}//'')eq'true';
			my $i = GakuUraUser::user_exists($m?'':$name, $m?$name:'');
			if (not_empty($name) && not_empty($passwd) && $i){
				my %d = GakuUraUser::user_data_convert(split("\t", get($GakuUraUser::user_list_file,$i+1)));
				if (password_verify($passwd, $d{'passwd'})){
					$_SESSION{$GakuUraUser::SKEY_ID} = $d{'id'};
					$_SESSION{$GakuUraUser::SKEY_NAME} = $d{'name'};
					$_SESSION{$GakuUraUser::SKEY_PASSWD} = $d{'passwd'};
					return exit_mv($_SESSION{$GakuUraUser::SKEY_FROM}//'../');
				}
			}
			$replace{'WARNING'} = 'ユーザー名またはパスワードが正しくありません。';
			GakuUraUser::log_report('login_failed',\%user_data);
		}
		$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('login');
	} elsif ($from eq 'regist'){
		#新規登録
		return GakuUra::not_found(0,'新規登録は無効に設定されています。') if !to_int($GakuUra::config{'login.regist'}// 0);
		if (list_isset(\%_POST,'user_name','mail','passwd') && GakuUra::check_csrf_token('regist',$csrf_token,1)){
			my %p = ('name',$_POST{'user_name'}, 'passwd',$_POST{'passwd'});
			$p{'mail'}=$_POST{'mail'} if !$GakuUraUser::is_auth_mail;
			if (not_empty($p{'passwd'})){
				$p{'passwd'} = password_hash($p{'passwd'}, PASSWORD_DEFAULT);
				my $r = GakuUraUser::change_user_data(\%p);
				if ($r){
					$replace{'WARNING'} = ('名前が入力されていません。','名前が長過ぎます。','このユーザーはすでに存在します。')[$r-1];
				} else {
					my $f = filter_mail($_POST{'mail'});
					if ($f && $GakuUraUser::is_auth_mail){
						return exit_mv('../../mail/') if set_otp($f);
					}
					return exit_mv('../../');
				}
			} else {
				$replace{'WARNING'} = 'パスワードが入力されていません。';
			}
		}
		$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('regist');
	} elsif ($from eq 'mail'){
		#mail本人確認
		unlink_by_date($GakuUraUser::mail_dir, 1800);
		return exit_mv('../') if(!$is_login||!exists($_SESSION{$GakuUraUser::SKEY_MAIL})||!(-f$GakuUraUser::mail_dir.'/'.$_SESSION{$GakuUraUser::SKEY_MAIL}));
		my $f = $GakuUraUser::mail_dir.'/'.$_SESSION{$GakuUraUser::SKEY_MAIL};
		my ($m, $p) = split("\t", get($f,1));
		if (exists $_POST{'otp'} && GakuUra::check_csrf_token('mail',$csrf_token,1)){
			if ($p eq $_POST{'otp'}){
				$user_data->{'mail'} = $m;
				GakuUraUser::change_user_data(\%user_data);
				unlink($f);
				delete $_SESSION{$GakuUraUser::SKEY_MAIL};
				return exit_mv('../');
			}
			$replace{'WARNING'} = 'OTPが違います。';
		}
		$replace{'CSRF_TOKEN'} = GakuUra::set_csrf_token('mail');
	}
	GakuUra::content_type('text/html');
	while (my ($k,$v) = each(%api_args)){
		$replace{'API_ARGS'} .= $k.'="'.$v.'" ';
	}
	GakuUra::htmlf('users', $from, \%replace);
}
1;
__END__;
