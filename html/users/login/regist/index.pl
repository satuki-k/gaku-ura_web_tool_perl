#!/usr/bin/env perl
sub GKR_DIR(){'../../../gaku-ura'}
BEGIN{push @INC,GKR_DIR.'/conf',GKR_DIR.'/main'}
use users;
gMain(GKR_DIR, 'regist');
