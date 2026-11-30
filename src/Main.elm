port module Main exposing (main)

import Browser
import Browser.Events
import Compiler exposing (CompileResult, Step)
import Html exposing (Html, button, div, h2, option, p, pre, select, text)
import Html.Attributes exposing (attribute, class, classList, disabled, hidden, id, property, type_, value)
import Html.Events exposing (on, onClick, onInput)
import Json.Decode as Decode
import Json.Encode as Encode


port compile : String -> Cmd msg


port compiled : (Encode.Value -> msg) -> Sub msg


main : Program (List Example) Model Msg
main =
    Browser.element
        { init = init
        , update = update
        , view = view
        , subscriptions = subscriptions
        }


type alias Example =
    { name : String
    , source : String
    }


type alias Model =
    { examples : List Example
    , source : String
    , result : Maybe CompileResult
    , chosenStep : Maybe String
    }


{-| Starts with the first example loaded and compiling.
-}
init : List Example -> ( Model, Cmd Msg )
init examples =
    let
        source =
            List.head examples |> Maybe.map .source |> Maybe.withDefault ""
    in
    ( { examples = examples, source = source, result = Nothing, chosenStep = Nothing }
    , if String.isEmpty source then
        Cmd.none

      else
        compile source
    )


type Msg
    = SourceChanged String
    | CompileRequested
    | ExampleChosen String
    | GotResult Encode.Value
    | StepChosen String


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        SourceChanged source ->
            ( { model | source = source }, Cmd.none )

        CompileRequested ->
            ( model, compile model.source )

        ExampleChosen name ->
            case List.filter (\example -> example.name == name) model.examples of
                example :: _ ->
                    ( { model | source = example.source }, compile example.source )

                [] ->
                    ( model, Cmd.none )

        GotResult payload ->
            ( { model | result = Just (Compiler.fromValue payload) }, Cmd.none )

        StepChosen label ->
            ( { model | chosenStep = Just label }, Cmd.none )


subscriptions : Model -> Sub Msg
subscriptions _ =
    Sub.batch
        [ compiled GotResult
        , Browser.Events.onKeyDown compileShortcut
        ]


view : Model -> Html Msg
view model =
    let
        ( steps, diagnostics ) =
            case model.result of
                Nothing ->
                    ( [], [] )

                Just result ->
                    ( result.steps, result.diagnostics )

        selected =
            selectedStep model.chosenStep steps
    in
    div [ class "layout" ]
        [ div [ class "pane" ]
            [ h2 [] [ text "Grammo" ]
            , codeEditor model.source
            , div [ class "toolbar" ]
                [ button [ onClick CompileRequested ] [ text "Compile" ]
                , examplePicker model.examples
                ]
            ]
        , div [ class "pane" ]
            [ h2 [] [ text "Output" ]
            , stepTabs (Maybe.map .label selected) steps
            , stepView selected
            , h2 [] [ text "Errors" ]
            , pre [ id "errors" ] [ text (String.join "\n\n" diagnostics) ]
            ]
        ]


{-| The step the user chose, if this result has it. Otherwise the last step that
produced output, so a failed compile shows how far it got.
-}
selectedStep : Maybe String -> List Step -> Maybe Step
selectedStep chosen steps =
    let
        isChosen step =
            Just step.label == chosen
    in
    case List.filter isChosen steps of
        step :: _ ->
            Just step

        [] ->
            List.filter (\step -> step.output /= Nothing) steps
                |> List.reverse
                |> List.head


{-| Steps that were not reached are shown but disabled.
-}
stepTabs : Maybe String -> List Step -> Html Msg
stepTabs selectedLabel steps =
    div [ class "tabs", attribute "role" "tablist" ]
        (List.map
            (\step ->
                let
                    isSelected =
                        Just step.label == selectedLabel
                in
                button
                    [ type_ "button"
                    , attribute "role" "tab"
                    , attribute "aria-selected"
                        (if isSelected then
                            "true"

                         else
                            "false"
                        )
                    , classList [ ( "selected", isSelected ) ]
                    , disabled (step.output == Nothing)
                    , onClick (StepChosen step.label)
                    ]
                    [ text step.label ]
            )
            steps
        )


{-| All children are always rendered and only hidden, so Elm keeps the same
output editor and graph instead of tearing them down and recreating them. DOT
output is drawn as a graph; everything else goes in the output editor.
-}
stepView : Maybe Step -> Html Msg
stepView selected =
    let
        output =
            Maybe.andThen .output selected

        graph =
            case output of
                Just (Compiler.Dot dot) ->
                    Just dot

                _ ->
                    Nothing

        language =
            case output of
                Just (Compiler.Stan _) ->
                    "stan"

                _ ->
                    ""

        ( shown, note ) =
            case output of
                Just (Compiler.Dot _) ->
                    ( "", Nothing )

                Nothing ->
                    case selected of
                        Just step ->
                            ( "", Just (step.label ++ " was not reached: compilation stopped earlier.") )

                        Nothing ->
                            ( "", Nothing )

                Just other ->
                    case Compiler.stepText other of
                        Just shownText ->
                            ( shownText, Nothing )

                        Nothing ->
                            ( "", Just "This frontend cannot display this kind of output yet." )
    in
    div [ class "step" ]
        [ p [ class "note", hidden (note == Nothing) ] [ text (Maybe.withDefault "" note) ]
        , outputEditor (graph /= Nothing) language shown
        , dotGraph graph
        ]


{-| Works as a menu: `value ""` returns it to the placeholder after each choice,
so the same example can be chosen again.
-}
examplePicker : List Example -> Html Msg
examplePicker examples =
    select [ attribute "aria-label" "Load an example", value "", onInput ExampleChosen ]
        (option [ attribute "value" "" ] [ text "Load an example…" ]
            :: List.map (\example -> option [ value example.name ] [ text example.name ]) examples
        )


codeEditor : String -> Html Msg
codeEditor source =
    Html.node "code-editor"
        [ property "language" (Encode.string "grammo")
        , property "value" (Encode.string source)
        , on "editor-change" (Decode.map SourceChanged (Decode.field "detail" Decode.string))
        ]
        []


{-| `language` picks the syntax highlighting: "stan", or "" for plain text.
-}
outputEditor : Bool -> String -> String -> Html Msg
outputEditor isHidden language code =
    Html.node "code-editor"
        [ id "code"
        , property "readonly" (Encode.bool True)
        , property "language" (Encode.string language)
        , property "value" (Encode.string code)
        , hidden isHidden
        ]
        []


dotGraph : Maybe String -> Html Msg
dotGraph graph =
    Html.node "dot-graph"
        [ property "dot" (Encode.string (Maybe.withDefault "" graph))
        , hidden (graph == Nothing)
        ]
        []


{-| Succeeds only for Ctrl+Enter or Cmd+Enter. A failed decoder sends no message.
-}
compileShortcut : Decode.Decoder Msg
compileShortcut =
    Decode.map3
        (\key ctrl meta ->
            if key == "Enter" && (ctrl || meta) then
                Decode.succeed CompileRequested

            else
                Decode.fail "Not the compile shortcut"
        )
        (Decode.field "key" Decode.string)
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "metaKey" Decode.bool)
        |> Decode.andThen identity
