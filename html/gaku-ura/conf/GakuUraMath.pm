package GakuUraMath;
#複数ページを区切り範囲で取り出す(ページネーション,階級生成)
#総数,分割量,n番目のページ(1スタート),重なり無し
#配列インデックス向けの[left,right,個数]配列を返す エラー判定は空配列
sub pages{
	my ($n,$step,$pgid,$uniq) = @_;
	return () if ($pgid //0)<1||($step// 0)<1||($n// 0)<1;
	$uniq //= 0;
	my $l = ($pgid-1)*$step;
	return () if $l >= $n;
	my $s = int($n/$step);
	$s+=1 if $n%$step;
	my $r = $pgid*$step;
	if ($r >= $n){
		$l-=$r-$n+1 if !$uniq;
		$r = $n;
	}
	($l,$r,$s);
}

