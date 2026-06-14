component extends="testbox.system.BaseSpec" {
    PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";

    function newClient( fake ) {
        return new cloudflareimages.CloudflareImages(
            accountId = "acct123", apiToken = "tok456",
            transport = arguments.fake, validate = false, useEnv = false
        );
    }

    function run() {
        describe( "CloudflareImages facade", function() {

            it( "throws ConfigError when creds are missing and env is disabled", function() {
                expect( function() {
                    new cloudflareimages.CloudflareImages( accountId = "", apiToken = "", useEnv = false );
                } ).toThrow( type = "CloudflareImages.ConfigError" );
            } );

            it( "generate() posts to the run URL with a Bearer header and prompt body", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) } );
                var cf = newClient( fake );

                var result = cf.generate( prompt = "a red fox", model = "@cf/sdxl", options = { "width": 512 } );

                var req = fake.getLastRequest();
                expect( req.method ).toBe( "POST" );
                expect( req.url ).toBe( "https://api.cloudflare.com/client/v4/accounts/acct123/ai/run/@cf/sdxl" );
                expect( req.headers[ "Authorization" ] ).toBe( "Bearer tok456" );
                // Cloudflare is case-sensitive: the serialized JSON keys MUST be
                // lowercase (CFML's serializeJSON uppercases dot-notation keys).
                // find() is case-sensitive; TestBox's toInclude is not.
                expect( find( '"prompt"', req.body ) ).toBeGT( 0 );
                expect( find( '"PROMPT"', req.body ) ).toBe( 0 );
                var sent = deserializeJSON( req.body );
                expect( sent.prompt ).toBe( "a red fox" );
                expect( sent.width ).toBe( 512 );
                expect( isBinary( result.getBinary() ) ).toBeTrue();
            } );

            it( "imageToImage() adds image_b64 to the body", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) } );
                var cf = newClient( fake );

                cf.imageToImage( prompt = "make it snow", image = binaryDecode( PNG, "base64" ), model = "@cf/sdxl" );

                var sent = deserializeJSON( fake.getLastRequest().body );
                expect( sent ).toHaveKey( "image_b64" );
                expect( sent.prompt ).toBe( "make it snow" );
            } );

            it( "inpaint() adds image_b64 and mask to the body", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "image/png", body: binaryDecode( PNG, "base64" ) } );
                var cf = newClient( fake );

                cf.inpaint( prompt = "fill it", image = binaryDecode( PNG, "base64" ), mask = binaryDecode( PNG, "base64" ), model = "@cf/sdxl" );

                var sent = deserializeJSON( fake.getLastRequest().body );
                expect( sent ).toHaveKey( "image_b64" );
                expect( sent ).toHaveKey( "mask" );
            } );

            it( "listModels() delegates to the catalog", function() {
                var fake = new tests.doubles.FakeTransport();
                fake.setResponse( { statusCode: 200, contentType: "application/json",
                    body: serializeJSON( { "success": true, "result": [ { "name": "@cf/m", "task": "Text-to-Image" } ] } ) } );
                var cf = newClient( fake );
                var models = cf.listModels();
                expect( models[ 1 ].name ).toBe( "@cf/m" );
            } );

        } );
    }
}
