#include "json.hpp"
#include "server.hpp"
#include <cstdlib>
#include <cstring>
#include <future>
#include <memory>
#include <stdexcept>

namespace {
using Json = nlohmann::json;

template <class T> T checked(yani::Result<T> value) {
  if (!value) throw std::runtime_error(value.error().message);
  return std::move(*value);
}

using Snapshot = Core::HistorySnapshot (Server::*)(size_t, size_t) const;
using Mutation = yani::Result<bool> (Server::*)(int64_t);
struct Collection {
  Snapshot snapshot;
  Mutation add;
  Mutation remove;
};
const std::map<std::string, Collection> collections{
    {"history", {&Server::getHistorySnapshot, &Server::addHistory, &Server::removeHistory}},
    {"favorites", {&Server::getFavoritesSnapshot, &Server::addFavorite, &Server::removeFavorite}},
    {"planned", {&Server::getPlannedSnapshot, &Server::addPlanned, &Server::removePlanned}},
    {"watching", {&Server::getWatchedSnapshot, &Server::addWatched, &Server::removeWatched}},
    {"completed", {&Server::getCompletedSnapshot, &Server::addCompleted, &Server::removeCompleted}},
    {"dropped", {&Server::getDroppedSnapshot, &Server::addDropped, &Server::removeDropped}}
};

yani::AnimeResult loadAnimeDetails(Server &server, std::int64_t id) {
  if (id <= 0) throw std::invalid_argument("Invalid anime ID");
  std::optional<yani::AnimeResult> cached;
  auto refresh = std::make_shared<std::promise<yani::Result<yani::AnimeResult>>>();
  const auto subscription = server.subscribeAnime(id,
      [&cached, refresh](std::int64_t, std::optional<yani::AnimeResult> anime,
                         bool updated, std::optional<yani::ApiError> error) {
        // Core delivers the initial snapshot before subscribeAnime returns.
        if (!updated) {
          cached = std::move(anime);
        } else if (anime) {
          refresh->set_value(std::move(*anime));
        } else {
          refresh->set_value(std::unexpected(error.value_or(
              yani::ApiError{.message = "Anime details unavailable"})));
        }
      });

  // A nonzero subscription receives one refresh and is then removed by Core.
  if (subscription != 0) {
    auto latest = refresh->get_future().get();
    if (latest || !cached) return checked(std::move(latest));
  }
  if (!cached) throw std::runtime_error("Anime details unavailable");
  return std::move(*cached);
}

Json dispatch(const Json &request) {
  static Core core;
  static Server server(core);
  const auto method = request.at("method").get<std::string>();
  const auto id = request.value("id", int64_t{0});
  if (method == "hello") return {{"abi", 1}, {"history_revision", server.getHistoryRevision()}};
  if (method == "feed") return checked(yani::getFeed()).schedule;
  if (method == "search") {
    yani::SearchInput search;
    if (request.contains("query")) search.q = request.at("query");
    if (request.contains("status")) search.status = std::vector<std::string>{request.at("status").get<std::string>()};
    search.limit = 50;
    search.offset = request.value("offset", 0u);
    if (request.contains("sort")) {
      search.sort = request.at("sort");
      search.sort_forward = *search.sort == "title";
    }
    if (request.contains("min_rating")) search.min_rating = request.at("min_rating");
    return checked(yani::searchTitles(search));
  }
  if (method == "details") {
    auto anime = Server::animeToJson(loadAnimeDetails(server, id));
    anime["favorite"] = server.isFavorite(id);
    anime["status"] = server.getStatus(id);
    if (auto save = server.getAnimeSaveData(id)) anime["save_data"] = Server::animeSaveDataToJson(*save);
    return anime;
  }
  if (method == "collection") {
    const auto &group = collections.at(request.at("collection").get<std::string>());
    auto items = Server::historyToJson((server.*group.snapshot)(request.value("offset", 0u), 50).items);
    if (items.empty()) return items;
    yani::SearchInput query;
    query.ids.emplace();
    for (const auto &item : items) query.ids->push_back(item.at("anime_id"));
    query.limit = query.ids->size();
    auto cards = yani::searchTitles(query);
    if (cards) {
      for (const auto &card : *cards)
        for (auto &item : items)
          if (card.anime_id == item.at("anime_id")) item["anime"] = card;
    }
    return items;
  }
  if (method == "change") {
    const auto &group = collections.at(request.at("collection").get<std::string>());
    const auto fn = request.at("add").get<bool>() ? group.add : group.remove;
    return checked((server.*fn)(id));
  }
  if (method == "progress") {
    return checked(server.updateAnimeSaveData({id, request.at("player"), request.at("dubber"),
                                               request.at("episode"), request.at("time")}));
  }
  if (method == "streams") {
    Json result = Json::array();
    for (const auto &stream : checked(server.getVideoOptions(request.at("iframe").get<std::string>())))
      result.push_back({{"quality", stream.quality}, {"url", stream.url}});
    return result;
  }
  if (method == "anilibria") return checked(server.getAnilibriaVideos(id));
  throw std::invalid_argument("Unknown AniParser request");
}
} // namespace

extern "C" char *aniparser_call(const char *request) noexcept {
  try {
    Json reply;
    try {
      reply["value"] = dispatch(Json::parse(request));
    } catch (const std::exception &error) {
      reply["error"] = error.what();
    }
    return strdup(reply.dump(-1, ' ', false, Json::error_handler_t::replace).c_str());
  } catch (...) {
    return nullptr;
  }
}

extern "C" void aniparser_free(char *reply) noexcept { free(reply); }
