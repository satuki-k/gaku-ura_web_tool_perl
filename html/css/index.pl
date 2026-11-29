#!/usr/bin/env perl
sub GKR_DIR(){'../gaku-ura'}
BEGIN{push @INC,GKR_DIR.'/conf',GKR_DIR.'/main'}
use src_link;
gMain(GKR_DIR,'css');
