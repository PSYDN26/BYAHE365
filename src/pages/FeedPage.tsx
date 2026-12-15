import { useState } from "react";
import { useAuth } from "../lib/AuthContext";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

type ReactionType = "heart" | "fire" | "clap" | "wow";

interface Post {
  id: number;
  author: string;
  authorType: "user" | "merchant" | "admin";
  avatar: string;
  handle: string;
  time: string;
  caption: string;
  image?: string;
  tag?: string;
  tagColor?: string;
  reactions: Record<ReactionType, number>;
  comments: number;
  shares: number;
  verified?: boolean;
}

const REACTION_EMOJIS: Record<ReactionType, string> = {
  heart: "❤️",
  fire: "🔥",
  clap: "👏",
  wow: "😮",
};

const SAMPLE_POSTS: Post[] = [
  {
    id: 1,
    author: "Byahe365",
    authorType: "admin",
    avatar: "/icons/ByaheOfficialLogo.svg",
    handle: "@byahe365",
    time: "Just now",
    caption: "Welcome to the Byahe365 Feed! Share your travels, discoveries, and experiences across Oriental Mindoro. 🌊 Tag your favorite spots and help fellow byaheros explore more. #Byahe365 #OrientalMindoro",
    image: "https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=800&q=80",
    tag: "OFFICIAL",
    tagColor: GREEN,
    reactions: { heart: 248, fire: 87, clap: 134, wow: 52 },
    comments: 43,
    shares: 19,
    verified: true,
  },
  {
    id: 2,
    author: "Calapan Eats",
    authorType: "merchant",
    avatar: "https://images.unsplash.com/photo-1504674900247-0877df9cc836?auto=format&fit=crop&w=100&q=80",
    handle: "@calaapaneats",
    time: "2 min ago",
    caption: "New menu drop! 🍜 Our famous Bulalo is back — rich bone broth simmered for 12 hours. Available all day. Order via Byahe365 Food now and get FREE rice for every order above ₱250! 🎉",
    image: "https://images.unsplash.com/photo-1569050467447-ce54b3bbc37d?auto=format&fit=crop&w=800&q=80",
    tag: "MERCHANT",
    tagColor: ORANGE,
    reactions: { heart: 92, fire: 61, clap: 14, wow: 23 },
    comments: 17,
    shares: 8,
    verified: true,
  },
  {
    id: 3,
    author: "Maria Santos",
    authorType: "user",
    avatar: "https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&w=100&q=80",
    handle: "@mariasantos",
    time: "15 min ago",
    caption: "Just got back from Apo Reef and I am speechless 😭🐠 The visibility was incredible — saw turtles, reef sharks, and endless coral gardens. Highly recommend Byahe365 Tours for the package booking. No stress, pure adventure! #ApoReef #Mindoro",
    image: "https://images.unsplash.com/photo-1544551763-46a013bb70d5?auto=format&fit=crop&w=800&q=80",
    reactions: { heart: 301, fire: 44, clap: 28, wow: 115 },
    comments: 56,
    shares: 34,
  },
  {
    id: 4,
    author: "Sabang Beach Resort",
    authorType: "merchant",
    avatar: "https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=100&q=80",
    handle: "@sabangbeachresort",
    time: "1 hr ago",
    caption: "Sunset views from our infinity pool 🌅 Book your staycation this weekend and get 30% off on all room types. Valid June 20–30 only. Limited slots! DM or book via Byahe365 Hotels. #SabangBeach #PuertoGalera",
    image: "https://images.unsplash.com/photo-1520250497591-112f2f40a3f4?auto=format&fit=crop&w=800&q=80",
    tag: "PROMO",
    tagColor: "#7c3aed",
    reactions: { heart: 178, fire: 23, clap: 41, wow: 67 },
    comments: 29,
    shares: 15,
    verified: true,
  },
  {
    id: 5,
    author: "Jose Dela Cruz",
    authorType: "user",
    avatar: "https://images.unsplash.com/photo-1507003211169-0a1dd7228f2d?auto=format&fit=crop&w=100&q=80",
    handle: "@josedelacruz",
    time: "3 hrs ago",
    caption: "Kinabuhi dito sa Mindoro is unmatched! 🌿 Took a solo ride from Calapan to Roxas and the mountain road views are just — chef's kiss. Booked my Byahe365 car at 5am, driver was on time. 10/10. #SoloByahe #Mindoro",
    image: "https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=800&q=80",
    reactions: { heart: 143, fire: 55, clap: 37, wow: 29 },
    comments: 22,
    shares: 11,
  },
];

function formatCount(n: number): string {
  if (n >= 1000) return (n / 1000).toFixed(1) + "k";
  return String(n);
}

function PostCard({ post }: { post: Post }) {
  const [userReaction, setUserReaction] = useState<ReactionType | null>(null);
  const [localReactions, setLocalReactions] = useState(post.reactions);
  const [showReactionPicker, setShowReactionPicker] = useState(false);
  const [showComments, setShowComments] = useState(false);

  function handleReaction(type: ReactionType) {
    if (userReaction === type) {
      setLocalReactions((r) => ({ ...r, [type]: r[type] - 1 }));
      setUserReaction(null);
    } else {
      if (userReaction) {
        setLocalReactions((r) => ({ ...r, [userReaction]: r[userReaction] - 1 }));
      }
      setLocalReactions((r) => ({ ...r, [type]: r[type] + 1 }));
      setUserReaction(type);
    }
    setShowReactionPicker(false);
  }

  const totalReactions = Object.values(localReactions).reduce((a, b) => a + b, 0);
  const topReactions = (Object.entries(localReactions) as [ReactionType, number][])
    .sort((a, b) => b[1] - a[1])
    .slice(0, 3)
    .map(([type]) => REACTION_EMOJIS[type]);

  const authorBg =
    post.authorType === "admin"
      ? GREEN
      : post.authorType === "merchant"
      ? ORANGE
      : "#6366f1";

  return (
    <div
      style={{
        background: "#fff",
        borderBottom: "1px solid #f1f5f9",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      {/* Author row */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          padding: "14px 16px 10px",
        }}
      >
        <div style={{ position: "relative", flexShrink: 0 }}>
          {post.authorType === "admin" ? (
            <div
              style={{
                width: 44,
                height: 44,
                borderRadius: "50%",
                background: GREEN,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                border: `2px solid ${GREEN}`,
              }}
            >
              <img
                src={post.avatar}
                alt={post.author}
                style={{ width: 28, height: 28, objectFit: "contain" }}
              />
            </div>
          ) : (
            <img
              src={post.avatar}
              alt={post.author}
              style={{
                width: 44,
                height: 44,
                borderRadius: "50%",
                objectFit: "cover",
                border: `2px solid ${authorBg}30`,
              }}
            />
          )}
          <div
            style={{
              position: "absolute",
              bottom: -2,
              right: -2,
              width: 16,
              height: 16,
              borderRadius: "50%",
              background: authorBg,
              border: "2px solid #fff",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
            }}
          >
            <i
              className={
                post.authorType === "admin"
                  ? "fa-solid fa-shield-halved"
                  : post.authorType === "merchant"
                  ? "fa-solid fa-store"
                  : "fa-solid fa-user"
              }
              style={{ fontSize: 6, color: "#fff" }}
            />
          </div>
        </div>

        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 5 }}>
            <span
              style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}
            >
              {post.author}
            </span>
            {post.verified && (
              <i
                className="fa-solid fa-circle-check"
                style={{ fontSize: 13, color: authorBg }}
              />
            )}
            {post.tag && (
              <span
                style={{
                  fontSize: 9,
                  fontWeight: 900,
                  color: "#fff",
                  background: post.tagColor,
                  padding: "2px 7px",
                  borderRadius: 999,
                  letterSpacing: 0.5,
                }}
              >
                {post.tag}
              </span>
            )}
          </div>
          <div style={{ fontSize: 11, color: "#94a3b8", fontWeight: 500 }}>
            {post.handle} · {post.time}
          </div>
        </div>

        <button
          style={{
            width: 32,
            height: 32,
            borderRadius: "50%",
            border: "none",
            background: "transparent",
            cursor: "pointer",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <i className="fa-solid fa-ellipsis" style={{ color: "#94a3b8", fontSize: 16 }} />
        </button>
      </div>

      {/* Caption */}
      <div style={{ padding: "0 16px 10px" }}>
        <p
          style={{
            fontSize: 14,
            color: "#1e293b",
            lineHeight: 1.6,
            margin: 0,
            fontWeight: 400,
          }}
        >
          {post.caption}
        </p>
      </div>

      {/* Image */}
      {post.image && (
        <div
          style={{
            width: "100%",
            aspectRatio: "4/3",
            overflow: "hidden",
            background: "#f1f5f9",
          }}
        >
          <img
            src={post.image}
            alt=""
            style={{ width: "100%", height: "100%", objectFit: "cover" }}
          />
        </div>
      )}

      {/* Reaction summary */}
      {totalReactions > 0 && (
        <div
          style={{
            padding: "8px 16px 0",
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
            <div style={{ display: "flex" }}>
              {topReactions.map((emoji, i) => (
                <span
                  key={i}
                  style={{
                    fontSize: 14,
                    marginLeft: i > 0 ? -4 : 0,
                    filter: "drop-shadow(0 1px 1px rgba(0,0,0,0.15))",
                  }}
                >
                  {emoji}
                </span>
              ))}
            </div>
            <span style={{ fontSize: 12, color: "#64748b", fontWeight: 500 }}>
              {formatCount(totalReactions)}
            </span>
          </div>
          <div style={{ display: "flex", gap: 12 }}>
            <span
              style={{ fontSize: 12, color: "#64748b", cursor: "pointer" }}
              onClick={() => setShowComments(!showComments)}
            >
              {post.comments} comments
            </span>
            <span style={{ fontSize: 12, color: "#64748b" }}>
              {post.shares} shares
            </span>
          </div>
        </div>
      )}

      {/* Action bar */}
      <div
        style={{
          display: "flex",
          alignItems: "stretch",
          borderTop: "1px solid #f8fafc",
          margin: "8px 0 0",
        }}
      >
        {/* React button */}
        <div style={{ flex: 1, position: "relative" }}>
          {showReactionPicker && (
            <div
              style={{
                position: "absolute",
                bottom: "calc(100% + 8px)",
                left: 8,
                background: "#fff",
                borderRadius: 999,
                padding: "8px 12px",
                display: "flex",
                gap: 4,
                boxShadow: "0 8px 32px rgba(0,0,0,0.16)",
                border: "1px solid #f1f5f9",
                zIndex: 10,
              }}
            >
              {(Object.entries(REACTION_EMOJIS) as [ReactionType, string][]).map(
                ([type, emoji]) => (
                  <button
                    key={type}
                    onClick={() => handleReaction(type)}
                    style={{
                      width: 36,
                      height: 36,
                      borderRadius: "50%",
                      border: "none",
                      background:
                        userReaction === type ? `${GREEN}15` : "transparent",
                      cursor: "pointer",
                      fontSize: 20,
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "center",
                      transform:
                        userReaction === type ? "scale(1.2)" : "scale(1)",
                      transition: "transform 0.15s",
                    }}
                  >
                    {emoji}
                  </button>
                )
              )}
            </div>
          )}
          <button
            onClick={() =>
              userReaction
                ? handleReaction(userReaction)
                : setShowReactionPicker(!showReactionPicker)
            }
            style={{
              width: "100%",
              height: 44,
              border: "none",
              background: "transparent",
              cursor: "pointer",
              display: "flex",
              alignItems: "center",
              justifyContent: "center",
              gap: 6,
              fontFamily: "inherit",
            }}
          >
            {userReaction ? (
              <span style={{ fontSize: 16 }}>
                {REACTION_EMOJIS[userReaction]}
              </span>
            ) : (
              <i
                className="fa-regular fa-heart"
                style={{ fontSize: 16, color: "#64748b" }}
              />
            )}
            <span
              style={{
                fontSize: 12,
                fontWeight: 700,
                color: userReaction ? GREEN : "#64748b",
              }}
            >
              React
            </span>
          </button>
        </div>

        {/* Comment */}
        <button
          onClick={() => setShowComments(!showComments)}
          style={{
            flex: 1,
            height: 44,
            border: "none",
            background: "transparent",
            cursor: "pointer",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            gap: 6,
            fontFamily: "inherit",
          }}
        >
          <i
            className="fa-regular fa-comment"
            style={{ fontSize: 16, color: showComments ? GREEN : "#64748b" }}
          />
          <span
            style={{
              fontSize: 12,
              fontWeight: 700,
              color: showComments ? GREEN : "#64748b",
            }}
          >
            Comment
          </span>
        </button>

        {/* Share */}
        <button
          style={{
            flex: 1,
            height: 44,
            border: "none",
            background: "transparent",
            cursor: "pointer",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            gap: 6,
            fontFamily: "inherit",
          }}
        >
          <i
            className="fa-solid fa-arrow-up-from-bracket"
            style={{ fontSize: 15, color: "#64748b" }}
          />
          <span style={{ fontSize: 12, fontWeight: 700, color: "#64748b" }}>
            Share
          </span>
        </button>
      </div>

      {/* Comment input (shown when toggled) */}
      {showComments && (
        <div
          style={{
            padding: "4px 16px 12px",
            borderTop: "1px solid #f8fafc",
          }}
        >
          <div style={{ fontSize: 11, color: "#94a3b8", marginBottom: 8, fontWeight: 600 }}>
            Comments ({post.comments})
          </div>
          <div
            style={{
              display: "flex",
              gap: 8,
              alignItems: "center",
            }}
          >
            <div
              style={{
                width: 30,
                height: 30,
                borderRadius: "50%",
                background: GREEN,
                flexShrink: 0,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
              }}
            >
              <i className="fa-solid fa-user" style={{ fontSize: 12, color: "#fff" }} />
            </div>
            <div
              style={{
                flex: 1,
                background: "#f8fafc",
                borderRadius: 20,
                padding: "8px 14px",
                fontSize: 13,
                color: "#94a3b8",
                border: "1.5px solid #f1f5f9",
              }}
            >
              Write a comment...
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

export default function FeedPage() {
  const { user } = useAuth();
  const [activeFilter, setActiveFilter] = useState<"all" | "following" | "nearby">("all");

  return (
    <div
      style={{
        minHeight: "100%",
        background: "#f8fafc",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
        paddingBottom: 8,
      }}
    >
      {/* Filter tabs */}
      <div
        style={{
          background: "#fff",
          borderBottom: "1px solid #f1f5f9",
          position: "sticky",
          top: 0,
          zIndex: 30,
        }}
      >
        {/* Filter tabs */}
        <div
          style={{
            display: "flex",
            gap: 0,
            padding: "10px 16px 0",
          }}
        >
          {(["all", "following", "nearby"] as const).map((f) => (
            <button
              key={f}
              onClick={() => setActiveFilter(f)}
              style={{
                padding: "8px 16px",
                border: "none",
                background: "transparent",
                cursor: "pointer",
                fontFamily: "inherit",
                fontSize: 13,
                fontWeight: activeFilter === f ? 800 : 500,
                color: activeFilter === f ? GREEN : "#94a3b8",
                borderBottom: activeFilter === f ? `2px solid ${GREEN}` : "2px solid transparent",
                transition: "all 0.15s",
              }}
            >
              {f === "all" ? "All" : f === "following" ? "Following" : "Nearby"}
            </button>
          ))}
        </div>
      </div>

      {/* Create post bar */}
      <div
        style={{
          background: "#fff",
          borderBottom: "1px solid #f1f5f9",
          padding: "12px 16px",
          display: "flex",
          gap: 10,
          alignItems: "center",
        }}
      >
        <div
          style={{
            width: 38,
            height: 38,
            borderRadius: "50%",
            background: GREEN,
            flexShrink: 0,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
          }}
        >
          <i className="fa-solid fa-user" style={{ fontSize: 14, color: "#fff" }} />
        </div>
        <div
          style={{
            flex: 1,
            background: "#f8fafc",
            borderRadius: 20,
            padding: "10px 16px",
            fontSize: 13,
            color: "#94a3b8",
            border: "1.5px solid #f1f5f9",
            cursor: "text",
          }}
        >
          Share your experience, {user?.display_name?.split(" ")[0] || "Byahero"}...
        </div>
        <button
          style={{
            width: 38,
            height: 38,
            borderRadius: "50%",
            border: "none",
            background: GREEN,
            cursor: "pointer",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            flexShrink: 0,
            boxShadow: `0 4px 12px ${GREEN}40`,
          }}
        >
          <i className="fa-solid fa-image" style={{ fontSize: 15, color: "#fff" }} />
        </button>
      </div>

      {/* Posts */}
      <div style={{ background: "#f8fafc" }}>
        {SAMPLE_POSTS.map((post) => (
          <PostCard key={post.id} post={post} />
        ))}
      </div>
    </div>
  );
}
