module Compiler exposing
    ( CompileResult(..)
    , Diagnostic
    , decoder
    , fromValue
    )

import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode


type alias Diagnostic =
    String


type CompileResult
    = Compiled { code : String, warnings : List Diagnostic }
    | Failed (List Diagnostic)


{-| The output of one compilation step. `Unknown` keeps the decoder working
when the compiler adds a kind this frontend does not know yet.
-}
type StepOutput
    = Text String
    | Dot String
    | Stan { code : String, errors : Maybe String }
    | Unknown String


{-| Decodes

    { error : string | null
    , steps : [ { label : string, result : null | { kind : string, ... } } ]
    }

For now only the last step is shown: its text becomes the code, and the
top-level `error` plus any errors attached to that step become diagnostics.
When there is both code and a diagnostic, the code is kept and the diagnostics
are shown as warnings.

-}
decoder : Decoder CompileResult
decoder =
    Decode.map2 fromFields
        (Decode.field "error" (Decode.nullable Decode.string))
        (Decode.field "steps" (Decode.list (Decode.field "result" (Decode.nullable stepOutputDecoder))))
        |> Decode.andThen identity


stepOutputDecoder : Decoder StepOutput
stepOutputDecoder =
    Decode.field "kind" Decode.string
        |> Decode.andThen
            (\kind ->
                case kind of
                    "text" ->
                        Decode.map Text (Decode.field "text" Decode.string)

                    "dot" ->
                        Decode.map Dot (Decode.field "text" Decode.string)

                    "stan" ->
                        Decode.map2 (\code errors -> Stan { code = code, errors = errors })
                            (Decode.field "code" Decode.string)
                            (Decode.field "errors" (Decode.nullable Decode.string))

                    other ->
                        Decode.succeed (Unknown other)
            )


fromFields : Maybe String -> List (Maybe StepOutput) -> Decoder CompileResult
fromFields error steps =
    let
        lastOutput =
            List.reverse steps |> List.head |> Maybe.andThen identity

        ( code, stepErrors ) =
            case lastOutput of
                Just (Text text) ->
                    ( Just text, [] )

                Just (Dot text) ->
                    ( Just text, [] )

                Just (Stan stan) ->
                    ( Just stan.code, List.filterMap identity [ stan.errors ] )

                Just (Unknown _) ->
                    ( Nothing, [] )

                Nothing ->
                    ( Nothing, [] )

        diagnostics =
            List.filterMap identity [ error ] ++ stepErrors
    in
    case ( code, diagnostics ) of
        ( Just text, _ ) ->
            Decode.succeed (Compiled { code = text, warnings = diagnostics })

        ( Nothing, [] ) ->
            Decode.fail "Expected the last step to have a result, or an error"

        ( Nothing, _ ) ->
            Decode.succeed (Failed diagnostics)


{-| Turns whatever arrived through the port into a result. A payload that does
not match the contract is reported to the user as a failure.
-}
fromValue : Encode.Value -> CompileResult
fromValue value =
    case Decode.decodeValue decoder value of
        Ok result ->
            result

        Err error ->
            Failed [ "Unexpected response from the compiler:\n" ++ Decode.errorToString error ]
