use strict;
use warnings;
use Test::More;
use Amazon::S3::Thin;
use Amazon::S3::Thin::Resource;

# RFC 3986 unreserved characters (A-Z a-z 0-9 - . _ ~) must not be percent-encoded.
# S3 compatible servers leave "~" as is when they calculate the signature,
# so sending "%7E" results in SignatureDoesNotMatch.

{
    package MockUA;
    sub new { bless {}, shift }
    sub request {
        my ($self, $request) = @_;
        return MockResponse->new($request);
    }
    package MockResponse;
    sub new { bless { request => $_[1] }, $_[0] }
    sub request { $_[0]->{request} }
    sub code { 200 }
    sub is_success { 1 }
    sub content { '' }
}

subtest 'urlencode' => sub {
    my $r = 'Amazon::S3::Thin::Resource';
    is $r->urlencode('AZaz09-._~'), 'AZaz09-._~', 'unreserved characters are kept';
    is $r->urlencode('a b+c%7E'), 'a%20b%2Bc%257E', 'other characters are still encoded';
    is $r->urlencode('dir/a~1.jpg', 1), 'dir/a~1.jpg', 'key with slash';
    is $r->urlencode('dir/a~1.jpg'), 'dir%2Fa~1.jpg', 'slash is encoded without allow_slash';
};

for my $version (2, 4) {
    subtest "request URI (signature v$version)" => sub {
        my $client = Amazon::S3::Thin->new({
            aws_access_key_id     => 'dummy',
            aws_secret_access_key => 'dummy',
            region                => 'ap-northeast-1',
            signature_version     => $version,
            ua                    => MockUA->new,
        });
        my $uri = $client->get_object('bucket', 'dir/120921_1110~001.jpg')->request->uri;
        like $uri, qr{/dir/120921_1110~001\.jpg$}, 'object key';
        unlike $uri, qr/%7E/i, 'no %7E';

        my $list = $client->list_objects('bucket', { prefix => 'a~' })->request->uri;
        like $list, qr/prefix=a~/, 'query string';
    };
}

done_testing;
