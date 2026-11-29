#このファイルはスタンドアロンで動作します。GakuUra.pmに依存しません
#データベースの操作
#例外処理やデータベースの種類による差異を自動で切り替え
#sqlite,mysql,mariadbを想定
package GakuUraSQL{
	use strict;
	use warnings;
	my $ENABLE_DBI = 0;
	foreach (@INC){
		if (-e $_.'/DBI.pm'){
			$ENABLE_DBI = 1;
			last;
		}
	}
	require DBI if $ENABLE_DBI;
	sub id_col{shift->{'id_col'}};
	sub error_msg{shift->{'error_msg'}};
	sub is_connect{shift->{'is_connect'}};
	#データベースの種類, データベースの名前, [ホスト, ユーザー名, パスワード, 追加パラメーター]
	sub new{
		return undef if @_ < 2;
		my ($class,$dbtype,$dbname,$host,$user,$passwd,$opt) = @_;
		$host //= '';
		$user //= '';
		$passwd //= '';
		$opt //= '';
		my $d = lc($dbtype);
		my $this = {
			'error_msg','',#例外
			'is_connect',0,#可用性
			'id_col','id',#プライマリキー
			'dbname',$dbname,
			'dbtype',$d,#sqlite,mysql
			'h',0#ハンドル
		};
		bless($this, $class);
		if ($ENABLE_DBI && grep{$_ eq $d}('sqlite','mysql','mariadb')){
			foreach my $i(DBI->available_drivers()){
				$dbtype=$i if lc($i)eq$d;
			}
			$opt=';'.$opt if $opt ne '';
			my $dsn = 'dbi:'.$dbtype.':';
			my $att = {'RaiseError',1,'PrintError',0};
			$this->{'is_connect'} = 1;
			eval{
				if ($d eq 'sqlite'){
					$this->{'dbname'}.='.db' if !(-f $this->{'dbname'}) && $this->{'dbname'}!~m/\.db$/;
					if (-f $this->{'dbname'}){
						open my $fp, '<', $this->{'dbname'};
						my $l = <$fp>//'';
						chomp($l);
						close $fp;
						if ($l ne '' && index($l, 'SQLite format ')!=0){
							$this->{'error_msg'} = 'is not DB file';
							$this->{'is_connect'} = 0;
						}
					}
					$this->{'h'}=DBI->connect($dsn.$this->{'dbname'}.$opt,'','',$att) if $this->{'is_connect'};
				} elsif ($host ne ''){
					$this->{'h'} = DBI->connect($dsn.'dbname='.$this->{'dbname'}.';host='.$host.$opt, $this->{'user'}, $this->{'passwd'}, $att);
				} else {
					$this->{'is_connect'} = 0;
				}
				unless (defined $this->{'h'}){
					$this->{'is_connect'} = 0;
				}
			};
			if ($@){
				$this->{'is_connect'} = 0;
				$this->{'error_msg'} = $@;
			}
		} else {
			$this->{'error_msg'} = 'unsupported database type';
			$this->{'is_connect'} = 0;
		}
		$this;
	}
	#table一覧取得
	sub get_tables{
		my $this = shift;
		my @t = ();
		return @t if !$this->{'is_connect'};
		eval{
			if ($this->{'dbtype'} eq 'sqlite'){
				my $p = $this->{'h'}->prepare('SELECT name FROM sqlite_master WHERE type=\'table\';');
				$p->execute();
				while (my $i = $p->fetch()){
					push(@t,$i->[0]) if $i->[0] ne 'sqlite_sequence';
				}
				$p->finish();
			} else {
				my $p = $this->{'h'}->prepare('SHOW TABLES;');
				$p->execute();
				while (my $i = $p->fetch()){
					push(@t, $i->[0]);
				}
				$p->finish();
			}
		};
		if ($@){
			$this->error_msg = $@;
		}
		@t;
	}
	#table存在確認
	sub table_exists{
		my ($this,$table) = @_;
		$table&&$this->{'is_connect'}&&grep{$_ eq $table}$this->get_tables();
	}
	#table作成 (table名, 列・型やオプション配列)	一意idは自動作成
	#例: (table_name, ['col_name'=>'型・オプション等',...]配列:2ペア配列,ハッシュリファレンスなど)
	sub make_table{
		my ($this,$table,@cols) = @_;
		@cols=%{$_[2]} if ref $_[2] eq 'HASH';
		@cols=@{$_[2]} if ref $_[2] eq 'ARRAY';
		return 0 if !$this->{'is_connect'}||!$table||@cols % 2;
		eval{
			my $q = $this->{'id_col'}.' INT PRIMARY KEY AUTO_INCREMENT';
			$q=$this->{'id_col'}.' INTEGER PRIMARY KEY AUTOINCREMENT' if $this->{'dbtype'} eq 'sqlite';
			for (my $i = 0;$i < @cols;$i += 2){
				my ($k,$v) = ($cols[$i],$cols[$i+1]);
				$q .= ",$k $v";
			}
			$this->{'h'}->do("CREATE TABLE IF NOT EXISTS $table ($q);");
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#table変更
	sub change_table{
		my ($this,$table,$new_name) = @_;
		return 0 if!$this->table_exists($table)||$this->table_exists($new_name);
		eval{
			$this->{'h'}->do("ALTER TABLE $table RENAME TO $new_name;");
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#table削除
	sub remove_table{
		my ($this,$table) = @_;
		return 0 if !defined $table;
		eval{
			$this->{'h'}->do("DROP TABLE IF EXISTS $table;");
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		return 1;
	}
	#行数を取得
	sub count_rows{
		my ($this,$table) = @_;
		my $c = 0;
		return $c if !$this->table_exists($table);
		eval{
			my $p = $this->{'h'}->prepare("SELECT COUNT(*) FROM $table;");
			$p->execute();
			$c = @{$p->fetch()}[0];
			$p->finish();
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		$c//0;
	}
	#行を追加 (table名, [列名=>値]配列:ハッシュリファレンスなど)
	sub append_row{
		my ($this,$table,@row) = @_;
		@row=%{$_[2]} if ref $_[2] eq 'HASH';
		@row=@{$_[2]} if ref $_[2] eq 'ARRAY';
		return 0 if !$this->table_exists($table) || @row % 2;
		eval{
			my @c = $this->get_cols($table);
			my @k = ();
			my @b = ();
			my @bl = ();
			for (my $j = 0;$j < @row;$j+=2){
				my ($i,$v) = ($row[$j],$row[$j+1]);
				if (grep{$_ eq $i}@c){
					push(@k, $i);
					push(@b, '?');
					push(@bl, $v);
				}
			}
			my $p = $this->{'h'}->prepare("INSERT INTO $table(".join(',',@k).") VALUES (".join(',',@b).");");
			$p->execute(@bl);
			$p->finish();
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#列の情報を取得 ハッシュを返すので順番は不安定です。正しい列順はget_colsを使ってください。
	sub get_cols_info{
		my ($this,$table) = @_;
		my %a = ();
		return %a if !$this->table_exists($table);
		eval{
			if ($this->{'dbtype'} eq 'sqlite'){
				my $p = $this->{'h'}->prepare("PRAGMA table_info($table);");
				$p->execute();
				while (my $i = $p->fetchrow_hashref()){
					$a{$i->{'name'}} = $i;
				}
				$p->finish();
			} else {
				my $p = $this->{'h'}->prepare("SHOW COLUMNS FROM $table;");
				$p->execute();
				while (my $i = $p->fetchrow_hashref()){
					$a{$i->{'Field'}} = $i;
				}
				$p->finish();
			}
		};
		if ($@){
			$this->{'error_msg'} = $@;
		}
		%a;
	}
	#列を取得
	sub get_cols{
		my ($this,$table) = @_;
		my @a = ();
		return @a if !$this->table_exists($table);
		eval{
			if ($this->{'dbtype'} eq 'sqlite'){
				my $p = $this->{'h'}->prepare("PRAGMA table_info($table);");
				$p->execute();
				while (my $i = $p->fetchrow_hashref()){
					push(@a, $i->{'name'});
				}
				$p->finish();
			} else {
				my $p = $this->{'h'}->prepare("SHOW COLUMNS FROM $table;");
				$p->execute();
				while (my $i = $p->fetchrow_hashref()){
					push(@a, $i->{'Field'});
				}
				$p->finish();
			}
		};
		if ($@){
			$this->{'error_msg'} = $@;
		}
		@a;
	}
	#列の情報をSQL文に使える引数文字列の配列で取得
	# ハッシュで返すので列の順番は不安定です。正しい順番を得るにはget_colsを使ってください。
	sub get_cols_type{
		my ($this,$table) = @_;
		my %i = $this->get_cols_info($table);
		my %a = ();
		return %a if %i < 1;
		if ($this->{'dbtype'} eq 'sqlite'){
			while (my ($k,$v) = each(%i)){
				$a{$k} = join('', $v->{'type'},$v->{'notnull'}?' NOT NULL':'',$v->{'dflt_value'}?' DEFAULT '.$v->{'dflt_value'}:'');
			}
		} else {
			while (my ($k,$v) = each(%i)){
				$a{$k} = join('', $v->{'Type'},$v->{'Null'}?' NOT NULL':'',$v->{'Default'}?' DEFAULT '.$v->{'Default'}:'');
			}
		}
		%a;
	}
	#行を取得 (table名, [取得する列, 条件式, 条件式のプレースホルダーリスト, 列名を指定して並び替え, 昇順])
	sub get_rows{
		my ($this,$table,$cols,$where,$where_fmt,$sort,$reverse) = @_;
		$cols //= [];
		$where //= '';
		$where_fmt //= [];
		$sort //= '';
		$reverse //= 0;
		my @rows = ();
		return @rows<1 if !$this->table_exists($table) || ref $cols ne 'ARRAY' || !ref $where_fmt;
		my @cl = $this->get_cols($table);
		my @c = ('*');
		if (@$cols > 0){
			@c = ();
			foreach my $i(@$cols){
				push(@c,$i) if grep{$_ eq $i}@cl;
			}
		}
		$where=' WHERE '.$where if $where ne '';
		if ($sort ne '' && grep{$_ eq $sort}@cl){
			$sort = ' ORDER BY '.$sort.' ';
			$sort .= $reverse?'DESC':'ASC';
		}
		eval{
			my $p = $this->{'h'}->prepare('SELECT '.join(',',@c).' FROM '.$table.$where.$sort.';');
			$p->execute(@$where_fmt) if ref $where_fmt eq 'ARRAY';
			$p->execute(%$where_fmt) if ref $where_fmt eq 'HASH';
			while (my $i = $p->fetchrow_hashref()){
				push(@rows, $i);
			}
			$p->finish();
		};
		if ($@){
			$this->{'error_msg'} = $@;
		}
		@rows;
	}
	#値を変更 (table名, [キー=>変更後の値,...]連想配列, [条件式, 条件式のプレースホルダーリスト])
	#例: 'table_name', ['key1'=>'value1','key2'=>value2], 'id=?', [$id]
	sub change_row{
		my ($this,$table,$replace,$where,$where_fmt) = @_;
		$where //= '';
		$where_fmt //= [];
		return 0 if !$this->table_exists($table) || ref $replace ne 'HASH';
		$where_fmt=[@_[4..$#_]] if !ref $where_fmt;
		$where=' WHERE '.$where if $where ne '';
		my @b = ();
		my @s = ();
		my $is_dict = ref $where_fmt eq 'HASH';
		if ($is_dict){
			while (my ($k,$v) = each(%$replace)){
				push(@s, "$k=:$k");
				push(@b, ':'.$k,$v);
			}
			while (my ($k,$v) = each(%$where_fmt)){
				push(@b, $k,$v);
			}
		} else {
			while (my ($k,$v) = each(%$replace)){
				push(@s, "$k=?");
				push(@b, $v);
			}
			foreach my $i(@$where_fmt){
				push(@b, $i);
			}

		}
		eval{
			my $p = $this->{'h'}->prepare("UPDATE $table SET ".join(',',@s)."$where;");
			$p->execute(@b);
			$p->finish();
		};
		if ($@){
			$this->{'errro_msg'} = $@;
			return 0;
		}
		1;
	}
	#列を変更 (table, 列名, これに変更, [型変更 sqliteは非対応])
	sub change_col{
		my ($this,$table,$col,$new_name,$type) = @_;
		$type //= '';
		return 0 if !$this->table_exists($table) || !$col || !$new_name;
		eval{
			$this->{'h'}->do("ALTER TABLE $table RENAME COLUMN $col TO $new_name;");
			$this->{'h'}->do("ALTER TABLE $table ALTER COLUMN $col $type;") if $type ne ''&&$this->{'dbtype'}ne'sqlite';
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#行を削除 whereを指定しないと全部削除
	sub remove_row{
		my ($this,$table,$where,@where_fmt) = @_;
		return 0 if !$this->table_exists($table);
		$where //= '';
		@where_fmt=@{$_[3]} if ref $_[3] eq 'ARRAY';
		@where_fmt=%{$_[3]} if ref $_[3] eq 'HASH';
		$where=' WHERE '.$where if $where ne '';
		eval{
			my $p = $this->{'h'}->prepare('DELETE FROM '.$table.$where.';');
			$p->execute(@where_fmt);
			$p->finish();
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#列を追加
	sub append_col{
		my ($this,$table,$name,$type) = @_;
		return 0 if !$this->table_exists($table) || !$name || !$type;
		eval{
			$this->{'h'}->do("ALTER TABLE $table ADD COLUMN $name $type;");
		};
		if($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#列を削除
	sub remove_col{
		my ($this,$table,$name) = @_;
		return 0 if !$this->table_exists($table) || !$name;
		eval{
			$this->{'h'}->do("ALTER TABLE $table DROP COLUMN $name;");
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		1;
	}
	#CSVインポート (table名, 単純二次元配列, 一行目をタイトルに使用, 既にtableが存在する場合に削除せず追記)
	sub import{
		my ($this,$table,$rows,$first_is_col,$add) = @_;
		return 0 if ref $rows ne 'ARRAY'||($first_is_col&&@$rows<2);
		$add //= 1;
		my @cols = ();
		my @col = ();
		my @pl = ();
		my @pp = ();
		my @a = ();
		my $s = 0;
		my $l = 0;
		foreach my $r(@$rows){
			$l=@$r if @$r>$l;
		}
		if ($first_is_col){
			my $idi = -1;
			my $i = 0;
			foreach (@{$rows->[0]}){
				$idi=$i if $_ eq $this->{'id_col'};
				push(@col, $_=~s/[ ()]/_/ogr);
				++$i;
			}
			for ($i = @col;$i < $l;++$i){
				push(@col,'C'.$i);
			}
			if ($idi != -1){
				--$l;
				undef($col[$idi]);
				@col = grep{defined$_}@col;
				for (my $n=@$rows,$i=0;$i<$n;++$i){
					undef($rows->[$i]->[$idi]);
					$rows->[$i] = [grep{defined$_}@{$rows->[$i]}];
				}
			}
			$s = 1;
		} else {
			for (my $i=0;$i<$l;++$i){
				push(@col, 'C'.$i);
			}
		}
		my $i = 0;
		foreach my $v(@col){
			my $r = $rows->[$s]->[$i]//'';
			my $t = 'TEXT';
			if ($r =~ m/^\d+$/o){
				$t = ($this->{'dbtype'}eq'sqlite')?'INTEGER':'INT';
			} elsif ($r =~ m/^\d*\.\d+$/o){
				$t = 'REAL';
			} elsif ($r =~ m/^(true,false)$/oi){
				$t = 'BOOL';
			}
			push(@cols, $v,$t);
			push(@pl, '?');
			++$i;
		}
		$this->remove_table($table) if !$add;
		if ($this->table_exists($table)){
			my @c = $this->get_cols($table);
			if (scalar @c != $l){
				$this->{'error_msg'} = 'not modify col';
				return 0;
			}
		} elsif (!$this->make_table($table, @cols)){
			return 0;
		}
		my $p = '('.join(',', @pl).')';
		for ($i = $s;$i < @$rows;++$i){
			my @v = @{$rows->[$i]};
			push(@a, $p);
			if (@v < $l){
				for (my $j = @v;$j < $l;++$j){
					push(@v, '');
				}
			}
			push(@pp, @v);
		}
		$this->exec_secure("INSERT INTO $table(".join(',',@col).") VALUES ".join(',',@a).";",@pp);
	}
	#CSVエクスポート (table名, 区切り文字,[カンマ、タブ、クォーテーションのみ可] エスケープモード[csv->\を使う html->エンティティに変換(推奨)])
	sub export{
		my ($this,$table,$sep,$esc) = @_;
		$sep //= ',';
		$esc //= 'html';
		return '' if !$this->table_exists($table);
		$sep=',' if $sep ne '';
		my %es = (',','&#44;',"\t",'&#09;','"','&#34;',"'",'&#39;');
		return '' if !exists($es{$sep})||!grep{$_ eq $esc}('csv','html');
		my @col = $this->get_cols($table);
		my @row = $this->get_rows($table);
		my @rows = ();
		$es{$sep}='\\'.$es{$sep} if $esc eq 'csv';
		my @f = ();
		foreach my $c(@col){
			my $r = $es{$sep};
			push(@f, $c=~s/\Q$sep\E/$r/gr);
		}
		push(@rows, join($sep,@f));
		foreach my $r(@row){
			my @d = ();
			foreach my $i(@col){
				my $p = $es{$sep};
				push(@d,($r->{$i}//'')=~s/$sep/$p/gr) if grep{$_ eq $i}@col;
			}
			push(@rows, join($sep,@d));
		}
		join("\n",@rows)."\n";
	}
	#プリペアドステートメントで実行
	sub exec_secure{
		my ($this,$q,@fmt) = @_;
		return 0 if !$this->{'is_connect'};
		@fmt=@{$_[2]} if ref $_[2] eq 'ARRAY';
		@fmt=%{$_[2]} if ref $_[2] eq 'HASH';
		my @r = ();
		eval{
			my $p = $this->{'h'}->prepare($q);
			$p->execute(@fmt);
			@r = $p->fetchrow_hashref();
		};
		if ($@){
			$this->{'error_msg'} = $@;
			return 0;
		}
		@r;
	}
	#任意クエリ実行
	sub exec{
		my ($this,$sql_query) = @_;
		return 0 if !$this->{'is_connect'};
		my @r = ();
		eval{
			my $p = $this->{'h'}->prepare($sql_query);
			$p->execute();
			@r = $p->fetchrow_hashref();
		};
		if ($@){
			$this->{'error_msg'} = $@;
		}
		@r;
	}
	#終了
	sub finish{
		my $this = shift;
		$this->{'h'}->disconnect();
		$this->{'is_connect'} = 0;
		1;
	}
	sub DESTROY{
		my $this = shift;
		$this->finish();
	}
}
1;
__END__
Example:
my $sql = GakuUraSQL->new('sqlite','example.db');
$sql->make_table('table1', 'A','INTEGER', 'B','TEXT', 'C', 'TEXT');
print "tables:\n";
print(join(',', $sql->get_tables()));
