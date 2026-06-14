component extends="testbox.system.BaseSpec" {
    function run() {
        describe( "harness", function() {
            it( "runs TestBox", function() {
                expect( 1 + 1 ).toBe( 2 );
            } );
        } );
    }
}
